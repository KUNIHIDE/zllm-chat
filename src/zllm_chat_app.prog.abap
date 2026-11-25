" 管理一个 0100 屏幕里的会话、用户操作和界面刷新时机。
CLASS ltc_app DEFINITION DEFERRED.
CLASS lcl_chat_app DEFINITION FINAL FRIENDS ltc_app.
  PUBLIC SECTION.
    METHODS open_screen.
    METHODS close.
    METHODS on_action IMPORTING iv_action TYPE string
                                iv_prompt TYPE string OPTIONAL
                                iv_program TYPE string OPTIONAL
                                iv_error TYPE string OPTIONAL.

  PRIVATE SECTION.
    DATA mv_open TYPE abap_bool.
    DATA mo_session    TYPE REF TO lcl_chat_session.
    DATA mv_session_no TYPE i VALUE 1.
    DATA mv_status     TYPE string.
    DATA mv_busy       TYPE abap_bool.

    METHODS replace_session RETURNING VALUE(rv_error) TYPE string.
    METHODS refresh.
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
    TRY.
        IF mo_session IS NOT BOUND.
          " 首次打开时初始化失败，允许用户修正配置后再次发送。
          mv_status = replace_session( ).
        ENDIF.
        IF mo_session IS BOUND.
          mv_status = 'DeepSeek 正在思考，请稍候……'.
          refresh( ).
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
    refresh( ).
  ENDMETHOD.

  METHOD refresh.
    DATA lt_messages TYPE zllm_msgs.
    DATA lv_tools TYPE string.
    DATA lv_error TYPE string.
    DATA lx_error TYPE REF TO cx_root.

    IF mv_open = abap_false.
      RETURN.
    ENDIF.
    TRY.
        IF mo_session IS BOUND.
          lt_messages = mo_session->get_messages( ).
          lv_tools = mo_session->registered_tools.
        ENDIF.
        PERFORM display_view USING lt_messages mv_session_no mv_status lv_tools CHANGING lv_error.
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
  ENDMETHOD.
ENDCLASS.

" 记录应用实际交给会话的正文，无需创建前台控件或模型客户端。
CLASS lcl_prompt_session DEFINITION INHERITING FROM lcl_chat_session FOR TESTING.
  PUBLIC SECTION.
    DATA calls TYPE i.
    DATA last_prompt TYPE string.
    METHODS send REDEFINITION.
ENDCLASS.
CLASS lcl_prompt_session IMPLEMENTATION.
  METHOD send.
    ADD 1 TO calls.
    last_prompt = iv_prompt.
  ENDMETHOD.
ENDCLASS.

CLASS ltc_app DEFINITION FOR TESTING DURATION SHORT RISK LEVEL HARMLESS.
  PRIVATE SECTION.
    DATA app TYPE REF TO lcl_chat_app.
    METHODS setup.
    METHODS new_and_clear FOR TESTING.
    METHODS planned_tools FOR TESTING.
    METHODS empty_and_busy FOR TESTING.
    METHODS quick_actions FOR TESTING.
    METHODS invalid_quick_input FOR TESTING.
    METHODS retry_after_failure FOR TESTING.
    METHODS chinese_post FOR TESTING.
ENDCLASS.
CLASS ltc_app IMPLEMENTATION.
  METHOD setup.
    CREATE OBJECT app.
  ENDMETHOD.
  METHOD new_and_clear.
    DATA lt_messages TYPE zllm_msgs.
    DATA ls_message TYPE zllm_msg.
    app->on_action( iv_action = 'NEW' ).
    cl_abap_unit_assert=>assert_equals( act = app->mv_session_no exp = 2 ).
    cl_abap_unit_assert=>assert_equals( act = app->mv_status exp = 'New session created' ).
    app->on_action( iv_action = 'CLEAR' ).
    cl_abap_unit_assert=>assert_equals( act = app->mv_session_no exp = 2 ).
    lt_messages = app->mo_session->get_messages( ).
    cl_abap_unit_assert=>assert_equals( act = lines( lt_messages ) exp = 1 ).
    READ TABLE lt_messages INDEX 1 INTO ls_message.
    cl_abap_unit_assert=>assert_equals( act = ls_message-role exp = zif_llm_client=>role_system ).
    " 会话状态只反馈用户操作；模型仍能从系统消息取得实际注册的工具名。
    cl_abap_unit_assert=>assert_true( boolc( app->mo_session->registered_tools CS 'GET_ENHANCEMENT_INFO' ) ).
    cl_abap_unit_assert=>assert_true( boolc( app->mo_session->registered_tools CS 'READ_DDIC' ) ).
    cl_abap_unit_assert=>assert_true( boolc( app->mo_session->registered_tools CS 'READ_SOURCE' ) ).
    cl_abap_unit_assert=>assert_true( boolc( app->mo_session->registered_tools CS 'SEARCH_SOURCE' ) ).
    cl_abap_unit_assert=>assert_equals( act = app->mv_status exp = 'Current conversation cleared' ).
    cl_abap_unit_assert=>assert_true( boolc( ls_message-content CS app->mo_session->registered_tools ) ).
  ENDMETHOD.
  METHOD planned_tools.
    DATA messages TYPE zllm_msgs.
    DATA html TYPE string.
    html = lcl_chat_view=>build_page( it_messages = messages iv_session_no = 1 iv_status = 'Ready'
                                      iv_registered_tools = 'READ_SOURCE, GET_ENHANCEMENT_INFO' ).
    DATA planned TYPE i.
    DATA label TYPE i.
    FIND '<div class="cardTitle">Planned</div>' IN html MATCH OFFSET planned.
    FIND 'GET_ENHANCEMENT_INFO ✓' IN html MATCH OFFSET label.
    cl_abap_unit_assert=>assert_true( boolc( label > planned AND planned > 0 ) ).
    cl_abap_unit_assert=>assert_false( boolc( html CS 'READ_DDIC ✓' ) ).
    html = lcl_chat_view=>build_page( it_messages = messages iv_session_no = 1 iv_status = 'Ready' ).
    cl_abap_unit_assert=>assert_false( boolc( html CS 'GET_ENHANCEMENT_INFO ✓' ) ).
  ENDMETHOD.
  METHOD empty_and_busy.
    app->on_action( iv_action = 'SEND' ).
    cl_abap_unit_assert=>assert_equals( act = app->mv_status exp = '没有收到输入内容。' ).
    app->mv_busy = abap_true.
    app->on_action( iv_action = 'NEW' ).
    cl_abap_unit_assert=>assert_equals( act = app->mv_session_no exp = 1 ).
    cl_abap_unit_assert=>assert_initial( app->mo_session ).
  ENDMETHOD.
  METHOD quick_actions.
    DATA lo_session TYPE REF TO lcl_prompt_session.
    DATA lv_newline TYPE string.
    DATA lv_error TYPE string.
    DATA lv_expected TYPE string.
    CREATE OBJECT lo_session.
    app->mo_session = lo_session.
    lv_newline = cl_abap_char_utilities=>newline.
    lv_error = `执行失败：A&B <X>` && cl_abap_char_utilities=>cr_lf && `  调用栈第二行`.
    app->on_action( iv_action = 'Q1' iv_program = cl_abap_char_utilities=>horizontal_tab && `/abc/y_demo ` ).
    lv_expected = '请使用 READ_SOURCE 读取 SAP ABAP 程序的真实源码，并简要说明程序结构和主要功能。'
                  && lv_newline && '程序名：/ABC/Y_DEMO'.
    cl_abap_unit_assert=>assert_equals( act = lo_session->last_prompt exp = lv_expected ).
    app->on_action( iv_action = 'Q2' iv_program = 'zreport' iv_prompt = '请重点说明写表逻辑。' ).
    lv_expected = '请使用 READ_SOURCE 读取 SAP ABAP 程序源码，分析主要功能、核心处理流程、关键调用和潜在风险。'
                  && lv_newline && '程序名：ZREPORT' && lv_newline && '补充说明：' && lv_newline && '请重点说明写表逻辑。'.
    cl_abap_unit_assert=>assert_equals( act = lo_session->last_prompt exp = lv_expected ).
    app->on_action( iv_action = 'Q3' iv_prompt = lv_error ).
    lv_expected = '请根据以下错误描述分析 SAP ABAP 错误，说明可能的原因和验证步骤。'
                  && lv_newline && '错误描述：' && lv_newline && lv_error.
    cl_abap_unit_assert=>assert_equals( act = lo_session->last_prompt exp = lv_expected ).
    app->on_action( iv_action = 'Q3' iv_program = 'zreport' iv_prompt = lv_error ).
    lv_expected = '请根据以下错误描述分析 SAP ABAP 错误，说明可能的原因和验证步骤。'
                  && lv_newline && '程序名：ZREPORT' && lv_newline && '错误描述：' && lv_newline && lv_error.
    cl_abap_unit_assert=>assert_equals( act = lo_session->last_prompt exp = lv_expected ).
    app->on_action( iv_action = 'SEND' iv_prompt = lv_error ).
    cl_abap_unit_assert=>assert_equals( act = lo_session->last_prompt exp = lv_error ).
    cl_abap_unit_assert=>assert_equals( act = lo_session->calls exp = 5 ).
  ENDMETHOD.
  METHOD invalid_quick_input.
    DATA lo_session TYPE REF TO lcl_prompt_session.
    DATA lv_blank TYPE string.
    DATA lv_max_name TYPE string.
    CREATE OBJECT lo_session.
    app->mo_session = lo_session.
    lv_blank = ` ` && cl_abap_char_utilities=>horizontal_tab && cl_abap_char_utilities=>cr_lf.
    lv_max_name = repeat( val = `Z` occ = 40 ).
    app->on_action( iv_action = 'Q1' iv_prompt = '没有指定程序' ).
    cl_abap_unit_assert=>assert_equals( act = app->mv_status exp = '请输入程序名。' ).
    app->on_action( iv_action = 'Q2' iv_program = lv_blank ).
    cl_abap_unit_assert=>assert_equals( act = app->mv_status exp = '请输入程序名。' ).
    app->on_action( iv_action = 'Q3' iv_program = 'ZREPORT' iv_prompt = lv_blank ).
    cl_abap_unit_assert=>assert_equals( act = app->mv_status exp = '请输入错误描述。' ).
    app->on_action( iv_action = 'Q2' iv_program = 'Z ONE' ).
    cl_abap_unit_assert=>assert_equals( act = app->mv_status exp = '程序名最多 40 个字符，不能包含空白。' ).
    app->on_action( iv_action = 'Q3' iv_program = 'Z' && lv_blank && 'ONE' iv_prompt = '失败' ).
    cl_abap_unit_assert=>assert_equals( act = app->mv_status exp = '程序名最多 40 个字符，不能包含空白。' ).
    app->on_action( iv_action = 'Q1' iv_program = lv_max_name && 'X' ).
    cl_abap_unit_assert=>assert_equals( act = app->mv_status exp = '程序名最多 40 个字符，不能包含空白。' ).
    cl_abap_unit_assert=>assert_equals( act = lo_session->calls exp = 0 ).
    app->on_action( iv_action = 'Q2' iv_program = lv_max_name iv_prompt = lv_blank ).
    cl_abap_unit_assert=>assert_initial( app->mv_status ).
    cl_abap_unit_assert=>assert_equals( act = lo_session->calls exp = 1 ).
    cl_abap_unit_assert=>assert_false( boolc( lo_session->last_prompt CS '补充说明：' ) ).
  ENDMETHOD.
  METHOD retry_after_failure.
    DATA lo_session TYPE REF TO lcl_test_session.
    CREATE OBJECT lo_session.
    app->mo_session = lo_session.
    cl_abap_unit_assert=>assert_initial( lo_session->initialize( ) ).
    lo_session->fake->fail_call = 1.
    app->on_action( iv_action = 'SEND' iv_prompt = '首次失败' ).
    cl_abap_unit_assert=>assert_not_initial( app->mv_status ).
    cl_abap_unit_assert=>assert_initial( app->mv_busy ).
    app->on_action( iv_action = 'SEND' iv_prompt = '再次发送' ).
    cl_abap_unit_assert=>assert_initial( app->mv_status ).
    cl_abap_unit_assert=>assert_equals( act = lo_session->fake->answers exp = 1 ).
  ENDMETHOD.
  METHOD chinese_post.
    DATA lt_post TYPE cnht_post_data_tab.
    DATA lv_value TYPE string.
    DATA lv_text TYPE string.
    APPEND 'other_prompt_b64=x&prom' TO lt_post.
    APPEND 'pt_b64=5L2g5aW9ICYgU0FQ&end=1' TO lt_post.
    PERFORM get_post_value USING lt_post `prompt_b64` CHANGING lv_value.
    PERFORM decode_b64url USING lv_value CHANGING lv_text.
    cl_abap_unit_assert=>assert_equals( act = lv_text exp = '你好 & SAP' ).
  ENDMETHOD.
ENDCLASS.
