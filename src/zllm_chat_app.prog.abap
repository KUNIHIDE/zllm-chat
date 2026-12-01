" 管理一个 0100 屏幕里的会话、用户操作和界面刷新时机。
CLASS lcl_chat_app DEFINITION FINAL.
  PUBLIC SECTION.
    METHODS open_screen.
    METHODS close.
    METHODS on_action IMPORTING iv_action TYPE string
                                iv_prompt TYPE string OPTIONAL
                                iv_program TYPE string OPTIONAL
                                iv_error TYPE string OPTIONAL
                                iv_draft_action TYPE string OPTIONAL.

  PRIVATE SECTION.
    DATA mv_open TYPE abap_bool.
    DATA mo_session    TYPE REF TO lcl_chat_session.
    DATA mv_session_no TYPE i VALUE 1.
    DATA mv_status     TYPE string.
    DATA mv_busy       TYPE abap_bool.
    DATA mv_history_page TYPE i.

    METHODS replace_session RETURNING VALUE(rv_error) TYPE string.
    METHODS refresh IMPORTING is_draft TYPE lcl_chat_view=>ty_history_options OPTIONAL.
    METHODS send_prompt IMPORTING iv_prompt TYPE string.
    METHODS quick_prompt IMPORTING iv_action TYPE string
                                   iv_program TYPE string
                                   iv_detail TYPE string
                         EXPORTING ev_prompt TYPE string
                                   ev_error TYPE string.
    METHODS on_progress FOR EVENT progress OF lcl_chat_session
      IMPORTING iv_text.
ENDCLASS.

CLASS lcl_chat_app IMPLEMENTATION.
  METHOD open_screen.
    DATA lv_error TYPE string.

    " PBO 每次返回屏幕都会执行，只有第一次需要创建控件和会话。
    IF mv_open = abap_true.
      RETURN.
    ENDIF.
    PERFORM open_view CHANGING lv_error.
    IF lv_error IS NOT INITIAL.
      PERFORM close_view.
      MESSAGE lv_error TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.
    mv_open = abap_true.
    mv_status = replace_session( ).
    refresh( ).
  ENDMETHOD.

  METHOD replace_session.
    DATA lo_next TYPE REF TO lcl_chat_session.
    DATA lx_error TYPE REF TO cx_root.

    " 新客户端完成提示词和工具注册后再替换旧会话。
    " 若模型配置有误，仍可查看旧消息，也可稍后重试。
    TRY.
        CREATE OBJECT lo_next.
        rv_error = lo_next->initialize( ).
      CATCH cx_root INTO lx_error.
        rv_error = lx_error->get_text( ).
    ENDTRY.
    IF rv_error IS NOT INITIAL.
      RETURN.
    ENDIF.

    IF mo_session IS BOUND.
      SET HANDLER me->on_progress FOR mo_session ACTIVATION abap_false.
    ENDIF.
    mo_session = lo_next.
    CLEAR mv_history_page.
    SET HANDLER me->on_progress FOR mo_session.
  ENDMETHOD.

  METHOD on_action.
    DATA lv_prompt TYPE string.

    IF iv_action = 'EXIT'.
      close( ).
      LEAVE PROGRAM.
    ENDIF.
    " 同步调用模型期间，刷新页面可能处理新的前台事件。
    " 忽略重复发送和切换会话，避免旧回复被写进新会话。
    IF mv_busy = abap_true.
      RETURN.
    ENDIF.
    IF iv_error IS NOT INITIAL.
      mv_status = iv_error.
      refresh( ).
      RETURN.
    ENDIF.

    CASE iv_action.
      WHEN 'SEND'.
        IF iv_prompt IS INITIAL.
          mv_status = '没有收到输入内容。'.
          refresh( ).
        ELSE.
          send_prompt( iv_prompt ).
        ENDIF.
      WHEN 'Q1' OR 'Q2' OR 'Q3'.
        quick_prompt( EXPORTING iv_action = iv_action iv_program = iv_program iv_detail = iv_prompt
                      IMPORTING ev_prompt = lv_prompt ev_error = mv_status ).
        IF mv_status IS INITIAL.
          send_prompt( lv_prompt ).
        ELSE.
          refresh( ).
        ENDIF.
      WHEN 'HISTORY_OLDER' OR 'HISTORY_NEWER'.
        IF iv_action = 'HISTORY_OLDER'.
          ADD 1 TO mv_history_page.
        ELSEIF mv_history_page > 0.
          SUBTRACT 1 FROM mv_history_page.
        ENDIF.
        refresh( VALUE #( draft_prompt = iv_prompt draft_program = iv_program draft_action = iv_draft_action ) ).
      WHEN 'NEW' OR 'CLEAR'.
        mv_status = replace_session( ).
        IF mv_status IS INITIAL.
          IF iv_action = 'NEW'.
            ADD 1 TO mv_session_no.
            mv_status = 'New session created'.
          ELSE.
            mv_status = 'Current conversation cleared'.
          ENDIF.
        ENDIF.
        refresh( ).
      WHEN OTHERS.
        mv_status = '未知操作：' && iv_action.
        refresh( ).
    ENDCASE.
  ENDMETHOD.

  METHOD send_prompt.
    DATA lx_error TYPE REF TO cx_root.

    mv_busy = abap_true.
    CLEAR mv_history_page.
    TRY.
        IF mo_session IS NOT BOUND.
          " 首次打开时初始化失败，允许用户修正配置后再次发送。
          mv_status = replace_session( ).
        ENDIF.
        IF mo_session IS BOUND.
          on_progress( 'DeepSeek 正在思考，请稍候……' ).
          mv_status = mo_session->send( iv_prompt ).
        ENDIF.
      CATCH cx_root INTO lx_error.
        mv_status = lx_error->get_text( ).
    ENDTRY.
    " 所有发送路径都在这里解除忙碌状态，并显示最终结果。
    mv_busy = abap_false.
    refresh( ).
  ENDMETHOD.

  METHOD on_progress.
    mv_status = iv_text.
    " 进度只更新 SAP GUI 状态栏。正文、工具回执与暂停选项由发送结束时统一刷新。
    CHECK mv_open = abap_true.
    DATA lv_text TYPE c LENGTH 73.
    lv_text = iv_text.
    CALL FUNCTION 'SAPGUI_PROGRESS_INDICATOR' EXPORTING text = lv_text EXCEPTIONS OTHERS = 1.
  ENDMETHOD.

  METHOD refresh.
    DATA lt_messages TYPE zllm_msgs.
    DATA lv_tools TYPE string.
    DATA lv_error TYPE string.
    DATA lx_error TYPE REF TO cx_root.
    DATA ls_history TYPE lcl_chat_view=>ty_history_options.

    IF mv_open = abap_false.
      RETURN.
    ENDIF.
    TRY.
        IF mo_session IS BOUND.
          lt_messages = mo_session->get_messages( ).
          lv_tools = mo_session->registered_tools.
        ENDIF.
        IF mv_history_page > 0.
          DATA(ls_range) = lcl_chat_view=>history_range( it_messages = lt_messages iv_page = mv_history_page ).
          mv_history_page = ls_range-page.
        ENDIF.
        ls_history = is_draft.
        ls_history-page = mv_history_page.
        PERFORM display_view USING lt_messages mv_session_no mv_status lv_tools ls_history CHANGING lv_error.
      CATCH cx_root INTO lx_error.
        lv_error = lx_error->get_text( ).
    ENDTRY.
    IF lv_error IS NOT INITIAL.
      " HTML 控件显示失败时，使用 SAP GUI 本身的状态栏。
      MESSAGE lv_error TYPE 'S' DISPLAY LIKE 'E'.
    ENDIF.
  ENDMETHOD.

  METHOD quick_prompt.
    DATA lv_program TYPE string.
    DATA lv_has_detail TYPE abap_bool.
    DATA lv_newline TYPE string.

    CLEAR: ev_prompt, ev_error.
    lv_newline = cl_abap_char_utilities=>newline.
    lv_program = iv_program.
    " 允许从其他窗口粘贴时带入的首尾空白，保留命名空间等程序名字符。
    REPLACE ALL OCCURRENCES OF REGEX '^[[:space:]]+|[[:space:]]+$' IN lv_program WITH ``.
    TRANSLATE lv_program TO UPPER CASE.
    IF lv_program IS INITIAL AND ( iv_action = 'Q1' OR iv_action = 'Q2' ).
      ev_error = '请输入程序名。'.
      RETURN.
    ENDIF.
    FIND REGEX '[[:space:]]' IN lv_program.
    IF sy-subrc = 0 OR strlen( lv_program ) > 40.
      ev_error = '程序名最多 40 个字符，不能包含空白。'.
      RETURN.
    ENDIF.
    " 只检查描述是否有可见文字，传给模型的正文保留原始缩进和换行。
    FIND REGEX '[^[:space:]]' IN iv_detail.
    lv_has_detail = boolc( sy-subrc = 0 ).
    CASE iv_action.
      WHEN 'Q1'.
        ev_prompt = '请使用 READ_SOURCE 读取 SAP ABAP 程序的真实源码，并简要说明程序结构和主要功能。'.
      WHEN 'Q2'.
        ev_prompt = '请使用 READ_SOURCE 读取 SAP ABAP 程序源码，分析主要功能、核心处理流程、关键调用和潜在风险。'.
      WHEN 'Q3'.
        IF lv_has_detail = abap_false.
          ev_error = '请输入错误描述。'.
          RETURN.
        ENDIF.
        ev_prompt = '请根据以下错误描述分析 SAP ABAP 错误，说明可能的原因和验证步骤。'.
    ENDCASE.
    IF lv_program IS NOT INITIAL.
      ev_prompt = ev_prompt && lv_newline && '程序名：' && lv_program.
    ENDIF.
    IF lv_has_detail = abap_true.
      IF iv_action = 'Q3'.
        ev_prompt = ev_prompt && lv_newline && '错误描述：'.
      ELSE.
        ev_prompt = ev_prompt && lv_newline && '补充说明：'.
      ENDIF.
      ev_prompt = ev_prompt && lv_newline && iv_detail.
    ENDIF.
  ENDMETHOD.

  METHOD close.
    IF mo_session IS BOUND.
      SET HANDLER me->on_progress FOR mo_session ACTIVATION abap_false.
      FREE mo_session.
    ENDIF.
    PERFORM close_view.
    CLEAR mv_open.
    CLEAR mv_busy.
    CLEAR mv_history_page.
  ENDMETHOD.
ENDCLASS.
