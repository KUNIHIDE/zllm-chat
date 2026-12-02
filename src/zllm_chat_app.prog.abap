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
    CONSTANTS gc_max_image_bytes TYPE i VALUE 2097152.
    DATA mv_open TYPE abap_bool.
    DATA mo_session    TYPE REF TO lcl_chat_session.
    DATA mv_session_no TYPE i VALUE 1.
    DATA mv_status     TYPE string.
    DATA mv_busy       TYPE abap_bool.
    DATA mv_history_page TYPE i.
    DATA mv_image TYPE xstring.
    DATA mv_image_mime TYPE string.
    DATA mv_image_name TYPE string.
    DATA mv_image_bytes TYPE i.
    DATA mv_image_context TYPE string.

    METHODS replace_session RETURNING VALUE(rv_error) TYPE string.
    METHODS refresh IMPORTING is_draft TYPE lcl_chat_view=>ty_history_options OPTIONAL.
    METHODS attach_image.
    METHODS clear_attachment.
    METHODS send_prompt IMPORTING iv_prompt TYPE string is_draft TYPE lcl_chat_view=>ty_history_options.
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
    DATA ls_draft TYPE lcl_chat_view=>ty_history_options.

    IF iv_action = 'EXIT'.
      close( ).
      LEAVE PROGRAM.
    ENDIF.
    " 同步调用模型期间，刷新页面可能处理新的前台事件。
    " 忽略重复发送和切换会话，避免旧回复被写进新会话。
    IF mv_busy = abap_true.
      RETURN.
    ENDIF.
    ls_draft-draft_prompt = iv_prompt.
    ls_draft-draft_program = iv_program.
    ls_draft-draft_action = iv_draft_action.
    IF iv_action = 'Q1' OR iv_action = 'Q2' OR iv_action = 'Q3'.
      ls_draft-draft_action = iv_action.
    ENDIF.
    IF iv_error IS NOT INITIAL.
      mv_status = iv_error.
      refresh( ls_draft ).
      RETURN.
    ENDIF.

    CASE iv_action.
      WHEN 'SEND'.
        FIND REGEX '[^[:space:]]' IN iv_prompt.
        IF sy-subrc <> 0 AND mv_image_bytes = 0.
          mv_status = '没有收到输入内容。'.
          refresh( ls_draft ).
        ELSE.
          send_prompt( iv_prompt = iv_prompt is_draft = ls_draft ).
        ENDIF.
      WHEN 'Q1' OR 'Q2' OR 'Q3'.
        quick_prompt( EXPORTING iv_action = iv_action iv_program = iv_program iv_detail = iv_prompt
                      IMPORTING ev_prompt = lv_prompt ev_error = mv_status ).
        IF mv_status IS INITIAL.
          send_prompt( iv_prompt = lv_prompt is_draft = ls_draft ).
        ELSE.
          refresh( ls_draft ).
        ENDIF.
      WHEN 'IMAGE_ATTACH'.
        mv_busy = abap_true.
        TRY.
            attach_image( ).
          CATCH cx_root.
            mv_status = '无法读取所选图片。'.
        ENDTRY.
        mv_busy = abap_false.
        refresh( ls_draft ).
      WHEN 'IMAGE_REMOVE'.
        clear_attachment( ).
        CLEAR mv_status.
        refresh( ls_draft ).
      WHEN 'HISTORY_OLDER' OR 'HISTORY_NEWER'.
        IF iv_action = 'HISTORY_OLDER'.
          ADD 1 TO mv_history_page.
        ELSEIF mv_history_page > 0.
          SUBTRACT 1 FROM mv_history_page.
        ENDIF.
        refresh( ls_draft ).
      WHEN 'NEW' OR 'CLEAR'.
        mv_status = replace_session( ).
        IF mv_status IS INITIAL.
          clear_attachment( ).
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

  METHOD attach_image.
    DATA lt_files TYPE filetable.
    DATA ls_file LIKE LINE OF lt_files.
    DATA lv_selection TYPE i.
    DATA lv_user_action TYPE i.
    DATA lv_path TYPE string.
    DATA lv_size TYPE i.
    DATA lv_uploaded TYPE i.
    DATA lt_binary TYPE solix_tab.
    DATA lv_image TYPE xstring.
    DATA lv_mime TYPE string.
    DATA lv_error TYPE string.

    CALL METHOD cl_gui_frontend_services=>file_open_dialog
      EXPORTING window_title = '选择一张图片（PNG 或 JPEG，最大 2 MiB）'
                file_filter = 'PNG/JPEG (*.png;*.jpg;*.jpeg)|*.png;*.jpg;*.jpeg|'
                multiselection = abap_false
      CHANGING file_table = lt_files rc = lv_selection user_action = lv_user_action
      EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0 OR lv_selection < 0.
      mv_status = '无法打开本地图片选择窗口。'.
      RETURN.
    ENDIF.
    IF lv_user_action = cl_gui_frontend_services=>action_cancel OR lv_selection = 0.
      RETURN.
    ENDIF.
    READ TABLE lt_files INDEX 1 INTO ls_file.
    IF sy-subrc <> 0 OR lv_selection <> 1 OR ls_file-filename IS INITIAL.
      mv_status = '请选择一张图片。'.
      RETURN.
    ENDIF.
    lv_path = ls_file-filename.
    CALL METHOD cl_gui_frontend_services=>file_get_size
      EXPORTING file_name = lv_path IMPORTING file_size = lv_size EXCEPTIONS OTHERS = 1.
    IF sy-subrc = 0.
      CALL METHOD cl_gui_cfw=>flush EXCEPTIONS OTHERS = 1.
    ENDIF.
    IF sy-subrc <> 0 OR lv_size <= 0 OR lv_size > gc_max_image_bytes.
      mv_status = '无法读取图片大小，或图片为空、超过 2 MiB。'.
      RETURN.
    ENDIF.

    CALL METHOD cl_gui_frontend_services=>gui_upload
      EXPORTING filename = lv_path filetype = 'BIN' IMPORTING filelength = lv_uploaded
      CHANGING data_tab = lt_binary EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0 OR lv_uploaded <= 0 OR lv_uploaded > gc_max_image_bytes OR lv_uploaded <> lv_size.
      mv_status = '无法读取图片，或文件大小已变化。请重新选择。'.
      RETURN.
    ENDIF.
    CALL FUNCTION 'SCMS_BINARY_TO_XSTRING'
      EXPORTING input_length = lv_uploaded IMPORTING buffer = lv_image
      TABLES binary_tab = lt_binary EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0 OR xstrlen( lv_image ) <> lv_uploaded.
      mv_status = '无法读取完整的图片。'.
      RETURN.
    ENDIF.
    FREE lt_binary.
    lcl_chat_session=>validate_image( EXPORTING iv_image = lv_image IMPORTING ev_mime = lv_mime ev_error = lv_error ).
    IF lv_error IS NOT INITIAL.
      mv_status = lv_error.
      RETURN.
    ENDIF.

    " 只有通过校验的替换才覆盖旧附件，路径不写入页面或会话。
    REPLACE ALL OCCURRENCES OF '\' IN lv_path WITH '/'.
    REPLACE FIRST OCCURRENCE OF REGEX '^.*/' IN lv_path WITH ''.
    mv_image = lv_image.
    mv_image_mime = lv_mime.
    mv_image_name = lv_path.
    mv_image_bytes = lv_uploaded.
    CLEAR mv_image_context.
    CLEAR mv_status.
  ENDMETHOD.

  METHOD clear_attachment.
    FREE mv_image.
    FREE mv_image_context.
    CLEAR: mv_image_mime, mv_image_name, mv_image_bytes.
  ENDMETHOD.

  METHOD send_prompt.
    DATA lx_error TYPE REF TO cx_root.
    DATA lv_question TYPE string.
    DATA lv_observation TYPE string.
    DATA lv_image_error TYPE string.
    DATA lv_recognizing TYPE abap_bool.

    mv_busy = abap_true.
    CLEAR mv_history_page.
    lv_question = iv_prompt.
    TRY.
        IF mo_session IS NOT BOUND.
          " 首次打开时初始化失败，允许用户修正配置后再次发送。
          mv_status = replace_session( ).
        ENDIF.
        IF mo_session IS BOUND.
          IF mv_image_bytes > 0.
            FIND REGEX '[^[:space:]]' IN lv_question.
            IF sy-subrc <> 0.
              lv_question = '请说明图片中可见的内容，并指出需要进一步确认的信息。'.
            ENDIF.
          ENDIF.
          IF mv_image IS NOT INITIAL.
            lv_recognizing = abap_true.
            on_progress( '正在识别图片，请稍候……' ).
            mo_session->recognize_image( EXPORTING iv_image = mv_image iv_mime = mv_image_mime iv_question = lv_question
                                         IMPORTING ev_observation = lv_observation ev_error = lv_image_error ).
            lv_recognizing = abap_false.
            IF lv_image_error IS INITIAL AND lv_observation IS INITIAL.
              lv_image_error = '图片识别没有返回可用内容，请重试。'.
            ENDIF.
            IF lv_image_error IS INITIAL.
              " 文本请求失败可以重试，沿用识别结果，不再保留或上传原图。
              mv_image_context = lv_observation.
              FREE mv_image.
              CLEAR mv_image_mime.
            ENDIF.
          ENDIF.
          IF lv_image_error IS INITIAL.
            on_progress( 'DeepSeek 正在思考，请稍候……' ).
            mv_status = mo_session->send( iv_prompt = lv_question iv_image_context = mv_image_context ).
            IF mv_status IS INITIAL.
              clear_attachment( ).
            ENDIF.
          ELSE.
            mv_status = lv_image_error.
          ENDIF.
        ENDIF.
      CATCH cx_root INTO lx_error.
        IF lv_recognizing = abap_true.
          mv_status = '图片识别失败，请重试。'.
        ELSE.
          mv_status = lx_error->get_text( ).
        ENDIF.
    ENDTRY.
    " 所有发送路径都在这里解除忙碌状态，并显示最终结果。
    mv_busy = abap_false.
    IF mv_status IS INITIAL.
      refresh( ).
    ELSE.
      refresh( is_draft ).
    ENDIF.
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
        ls_history-image_name = mv_image_name.
        ls_history-image_bytes = mv_image_bytes.
        ls_history-image_recognized = boolc( mv_image_context IS NOT INITIAL ).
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
          IF mv_image_bytes = 0.
            ev_error = '请输入错误描述，或附加一张图片。'.
            RETURN.
          ENDIF.
          ev_prompt = '请根据附图分析 SAP ABAP 错误，说明可能的原因和验证步骤。'.
        ELSE.
          ev_prompt = '请根据以下错误描述分析 SAP ABAP 错误，说明可能的原因和验证步骤。'.
        ENDIF.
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
    clear_attachment( ).
    CLEAR mv_open.
    CLEAR mv_busy.
    CLEAR mv_history_page.
  ENDMETHOD.
ENDCLASS.
