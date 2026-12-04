REPORT zllm_chat.

TYPE-POOLS cntl.

" 屏幕 0100 绑定的功能码字段，名称须与屏幕定义一致。
DATA ok_code TYPE sy-ucomm.

CLASS lcl_event_receiver DEFINITION.

  PUBLIC SECTION.

    METHODS:
      on_sapevent
        FOR EVENT sapevent OF cl_gui_html_viewer
        IMPORTING
          action
          frame
          getdata
          postdata
          query_table.

ENDCLASS.

DATA go_html TYPE REF TO cl_gui_html_viewer.
DATA go_events TYPE REF TO lcl_event_receiver.
DATA gv_view_revision TYPE i.

INCLUDE zllm_chat_session.
INCLUDE zllm_chat_store.
INCLUDE zllm_chat_view.
INCLUDE zllm_chat_app.

DATA go_app TYPE REF TO lcl_chat_app.

CLASS lcl_event_receiver IMPLEMENTATION.
  METHOD on_sapevent.
    CHECK go_app IS BOUND.
    DATA lv_program TYPE string.
    DATA lv_prompt TYPE string.
    DATA lv_error TYPE string.
    DATA lv_action TYPE string.
    DATA lv_draft_action TYPE string.
    DATA lv_session_id TYPE string.
    DATA lv_skill_payload TYPE string.
    DATA lv_skill_etag TYPE string.
    DATA lv_encoded TYPE string.
    DATA lv_view_token TYPE string.
    DATA lv_ticket TYPE string.
    DATA lv_font_value TYPE string.
    DATA lv_font_scale TYPE i.
    lv_action = action.
    " 先解码完整的 POST 数据，再将动作和正文交给应用层。
    IF lv_action = 'SEND'.
      PERFORM read_submission USING postdata CHANGING lv_action lv_program lv_prompt lv_error.
    ELSEIF lv_action = 'HISTORY_OLDER' OR lv_action = 'HISTORY_NEWER'
      OR lv_action = 'IMAGE_ATTACH' OR lv_action = 'IMAGE_REMOVE'
      OR lv_action = 'NEW'
      OR lv_action = 'SESSION_RETRY' OR lv_action = 'SESSION_COPY' OR lv_action = 'SESSION_DISCARD'.
      PERFORM read_submission USING postdata CHANGING lv_draft_action lv_program lv_prompt lv_error.
    ELSEIF lv_action = 'CLEAR' OR lv_action = 'SESSION_OPEN' OR lv_action = 'SESSION_PIN'
      OR lv_action = 'SESSION_UNPIN' OR lv_action = 'SESSION_DELETE'.
      PERFORM get_post_value USING postdata `conversation_id` CHANGING lv_session_id.
      PERFORM read_submission USING postdata CHANGING lv_draft_action lv_program lv_prompt lv_error.
    ELSEIF lv_action = 'SKILL_MANAGE' OR lv_action = 'SKILL_PICK' OR lv_action = 'SKILL_CLOSE'
      OR lv_action = 'SKILL_UPLOAD' OR lv_action = 'SKILL_CANCEL' OR lv_action = 'SKILL_INSTALL'
      OR lv_action = 'SKILL_ENABLE' OR lv_action = 'SKILL_DISABLE' OR lv_action = 'SKILL_DELETE'
      OR lv_action = 'SKILL_APPLY' OR lv_action = 'SKILL_CLEAR'.
      PERFORM read_submission USING postdata CHANGING lv_draft_action lv_program lv_prompt lv_error.
      IF lv_error IS INITIAL.
        PERFORM get_post_value USING postdata `skill_value_b64` CHANGING lv_encoded.
        PERFORM get_post_value USING postdata `skill_etag` CHANGING lv_skill_etag.
        IF strlen( lv_skill_etag ) > 32.
          lv_error = '技能确认参数无效，请刷新后重试。'.
        ELSEIF lv_encoded IS NOT INITIAL.
          PERFORM decode_b64url USING lv_encoded CHANGING lv_skill_payload.
          IF lv_skill_payload IS INITIAL. lv_error = '技能操作参数解码失败。'. ENDIF.
        ENDIF.
      ENDIF.
    ENDIF.
    IF postdata IS NOT INITIAL.
      PERFORM get_post_value USING postdata `view_token` CHANGING lv_view_token.
    ENDIF.
    IF lv_action = 'SEND' OR lv_action = 'Q1' OR lv_action = 'Q2' OR lv_action = 'Q3'
       OR lv_action = 'RUN_POLL' OR lv_action = 'RUN_RETRY' OR lv_action = 'RUN_CONTINUE'
       OR lv_action = 'RUN_FINISH' OR lv_action = 'FONT_SCALE'.
      PERFORM get_post_value USING postdata `send_ticket` CHANGING lv_ticket.
    ENDIF.
    IF lv_action = 'FONT_SCALE'.
      PERFORM get_post_value USING postdata `font_scale` CHANGING lv_font_value.
      IF strlen( lv_font_value ) BETWEEN 2 AND 3 AND lv_font_value CO '0123456789'.
        lv_font_scale = lv_font_value.
      ENDIF.
    ENDIF.
    go_app->on_action( iv_action = lv_action iv_program = lv_program iv_prompt = lv_prompt iv_error = lv_error
      iv_draft_action = lv_draft_action iv_session_id = lv_session_id iv_skill_payload = lv_skill_payload iv_skill_etag = lv_skill_etag
      iv_view_token = lv_view_token iv_ticket = lv_ticket iv_font_scale = lv_font_scale ).
  ENDMETHOD.
ENDCLASS.

START-OF-SELECTION.
  CALL SCREEN 0100.
  PERFORM close_app.

MODULE status_0100 OUTPUT.
  SET PF-STATUS 'STATUS_0100'.
ENDMODULE.

MODULE pbo_0100 OUTPUT.
  " ZAI 直接进入屏幕；SE38 通过 CALL SCREEN 进入。两条路径都先经过 PBO。
  PERFORM ensure_app.
  go_app->open_screen( ).
ENDMODULE.

MODULE pai_0100 INPUT.
  CASE sy-ucomm.
    WHEN 'BACK' OR 'EXIT' OR 'CANCEL'.
      PERFORM close_app.
      LEAVE PROGRAM.
  ENDCASE.
  CLEAR sy-ucomm.
ENDMODULE.

MODULE user_command_0100 INPUT.
  " 普通 HTML 按钮由 Viewer 的 SAPEVENT 回调交给应用对象。
ENDMODULE.

MODULE exit_module_0100 INPUT.
  DATA lv_exit_code TYPE sy-ucomm.
  lv_exit_code = ok_code.
  CLEAR ok_code.
  CASE lv_exit_code.
    WHEN 'BACK' OR 'EXIT'.
      PERFORM close_app.
      LEAVE PROGRAM.
    WHEN 'CANCEL'.
      " ZAI 没有报表调用点，离开当前屏幕前就要释放控件和会话。
      PERFORM close_app.
      LEAVE TO SCREEN 0.
  ENDCASE.
ENDMODULE.

FORM ensure_app.
  " 回车或处理用户命令后会再次执行 PBO，应沿用当前会话。
  IF go_app IS NOT BOUND.
    CREATE OBJECT go_app.
  ENDIF.
ENDFORM.

FORM close_app.
  IF go_app IS BOUND.
    go_app->close( ).
    CLEAR go_app.
  ENDIF.
ENDFORM.

" 屏幕适配层保留已验证的控件注册、表单接收及页面装载方式。
FORM open_view CHANGING cv_error TYPE string.
  DATA lt_events TYPE cntl_simple_events.
  DATA ls_event TYPE cntl_simple_event.
  " 0100 只显示聊天页。使用当前屏幕的顶层容器，Viewer 随工作区域缩放。
  CREATE OBJECT go_html EXPORTING parent = cl_gui_container=>default_screen query_table_disabled = 'X'
    EXCEPTIONS OTHERS = 1.
  IF sy-subrc <> 0.
    cv_error = '创建 HTML Viewer 失败。'.
    RETURN.
  ENDIF.
  CREATE OBJECT go_events.
  SET HANDLER go_events->on_sapevent FOR go_html.
  ls_event-eventid = go_html->m_id_sapevent.
  ls_event-appl_event = 'X'.
  APPEND ls_event TO lt_events.
  CALL METHOD go_html->set_registered_events
    EXPORTING events = lt_events EXCEPTIONS OTHERS = 1.
  IF sy-subrc <> 0.
    cv_error = '注册 SAPEVENT 失败。'.
  ENDIF.
ENDFORM.

FORM display_view USING it_messages TYPE zllm_msgs iv_session_no TYPE i iv_status TYPE string
                        iv_registered_tools TYPE string is_history TYPE lcl_chat_view=>ty_history_options iv_patch TYPE string
                  CHANGING cv_error TYPE string.
  DATA lv_html TYPE string.
  DATA lt_html TYPE w3htmltab.
  DATA lv_html_url TYPE c LENGTH 255.
  IF iv_patch IS INITIAL.
    CLEAR gv_view_revision.
    lv_html = lcl_chat_view=>build_page( it_messages = it_messages iv_session_no = iv_session_no iv_status = iv_status
      iv_registered_tools = iv_registered_tools is_history = is_history ).
  ELSE.
    ADD 1 TO gv_view_revision.
    lv_html = lcl_chat_view=>build_update( it_messages = it_messages iv_session_no = iv_session_no iv_status = iv_status
      iv_registered_tools = iv_registered_tools is_history = is_history iv_patch = iv_patch iv_revision = gv_view_revision ).
  ENDIF.
  IF lv_html IS INITIAL. cv_error = '无法生成页面更新。'. RETURN. ENDIF.

  CLEAR lt_html.

  CALL FUNCTION 'CONVERT_STRING_TO_TABLE'
    EXPORTING
      i_string         = lv_html
      i_tabline_length = 255
    TABLES
      et_table         = lt_html
    EXCEPTIONS
      OTHERS           = 1.

  IF sy-subrc <> 0.

    cv_error = 'HTML转换失败'.
    RETURN.

  ENDIF.

  CALL METHOD go_html->load_data
    EXPORTING
      type    = 'text'
      subtype = 'html'
    IMPORTING
      assigned_url = lv_html_url
    CHANGING
      data_table = lt_html
    EXCEPTIONS
      OTHERS = 1.

  IF sy-subrc <> 0.

    cv_error = 'HTML Viewer LOAD_DATA失败'.
    RETURN.

  ENDIF.

  IF iv_patch IS INITIAL.
    CALL METHOD go_html->show_url EXPORTING url = lv_html_url EXCEPTIONS OTHERS = 1.
  ELSE.
    " 更新隐藏传输帧，保留父页中仍在编辑的输入控件。
    CALL METHOD go_html->show_url EXPORTING url = lv_html_url frame = 'chatUpdateFrame' EXCEPTIONS OTHERS = 1.
  ENDIF.

  IF sy-subrc = 0.
    CALL METHOD cl_gui_cfw=>flush EXCEPTIONS OTHERS = 1.
  ENDIF.
  IF sy-subrc <> 0.
    cv_error = 'HTML Viewer 显示页面失败。'.
  ENDIF.
ENDFORM.

FORM read_submission USING it_post TYPE cnht_post_data_tab
                     CHANGING cv_action TYPE string cv_program TYPE string
                              cv_prompt TYPE string cv_error TYPE string.
  DATA lv_mode TYPE string.
  DATA lv_encoded TYPE string.
  CLEAR: cv_program, cv_prompt, cv_error.
  cv_action = 'SEND'.
  PERFORM get_post_value USING it_post `quick_mode` CHANGING lv_mode.
  CASE lv_mode.
    WHEN 'Q1' OR 'Q2' OR 'Q3'.
      cv_action = lv_mode.
    WHEN space.
      " 普通消息和原来的单字段表单都走 SEND。
    WHEN OTHERS.
      cv_error = '无法识别快捷操作，请重新选择。'.
      RETURN.
  ENDCASE.
  PERFORM get_post_value USING it_post `program_b64` CHANGING lv_encoded.
  IF lv_encoded IS NOT INITIAL.
    PERFORM decode_b64url USING lv_encoded CHANGING cv_program.
    IF cv_program IS INITIAL.
      cv_error = '程序名解码失败。'.
      RETURN.
    ENDIF.
  ENDIF.
  PERFORM get_post_value USING it_post `prompt_b64` CHANGING lv_encoded.
  IF lv_encoded IS NOT INITIAL.
    PERFORM decode_b64url USING lv_encoded CHANGING cv_prompt.
    IF cv_prompt IS INITIAL.
      cv_error = '输入内容解码失败。'.
    ENDIF.
  ENDIF.
ENDFORM.

FORM get_post_value
  USING
    it_post TYPE cnht_post_data_tab
    iv_name TYPE string
  CHANGING
    cv_value TYPE string.

  DATA: lv_post   TYPE string,
        lv_prefix TYPE string,
        lv_len    TYPE i,
        lt_fields TYPE STANDARD TABLE OF string,
        lv_field  TYPE string.

  CLEAR cv_value.
  " 控件把表单拆成固定宽度的行，边界可能落在字段名或值的中间。
  " Base64URL 只含字母、数字、减号和下划线，没有空格。
  " 先拼接所有行，默认去掉行尾填充空格；然后才按表单字段分隔符拆分。
  CONCATENATE LINES OF it_post INTO lv_post.
  SPLIT lv_post AT '&' INTO TABLE lt_fields.

  CONCATENATE iv_name '=' INTO lv_prefix.
  lv_len = strlen( lv_prefix ).
  LOOP AT lt_fields INTO lv_field.
    IF strlen( lv_field ) < lv_len.
      CONTINUE.
    ENDIF.
    " 只匹配字段开头，避免把 other_prompt_b64 当成 prompt_b64。
    IF lv_field(lv_len) = lv_prefix.
      cv_value = lv_field+lv_len.
      RETURN.
    ENDIF.
  ENDLOOP.
ENDFORM.

FORM decode_b64url
  USING
    iv_b64url TYPE string
  CHANGING
    cv_text   TYPE string.

  DATA:
    lv_b64 TYPE string,
    lv_len TYPE i,
    lv_mod TYPE i,
    lv_xstr TYPE xstring.

  CLEAR cv_text.

  lv_b64 = iv_b64url.

  REPLACE ALL OCCURRENCES OF '-'
    IN lv_b64 WITH '+'.

  REPLACE ALL OCCURRENCES OF '_'
    IN lv_b64 WITH '/'.

  lv_len = strlen( lv_b64 ).
  lv_mod = lv_len MOD 4.

  IF lv_mod = 2.

    CONCATENATE lv_b64 '=='
      INTO lv_b64.

  ELSEIF lv_mod = 3.

    CONCATENATE lv_b64 '='
      INTO lv_b64.

  ENDIF.

  CALL FUNCTION 'SCMS_BASE64_DECODE_STR'
    EXPORTING
      input  = lv_b64
    IMPORTING
      output = lv_xstr
    EXCEPTIONS
      failed = 1
      OTHERS = 2.

  IF sy-subrc <> 0.

    RETURN.

  ENDIF.

  TRY.

      cv_text =
        cl_abap_codepage=>convert_from(
          source = lv_xstr
        ).

    CATCH cx_root.

      CLEAR cv_text.

  ENDTRY.

ENDFORM.

FORM close_view.

  IF go_html IS BOUND.

    CALL METHOD go_html->free
      EXCEPTIONS
        OTHERS = 1.

  ENDIF.

  FREE go_html.


  FREE go_events.
ENDFORM.
