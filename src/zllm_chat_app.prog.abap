" 管理一个 0100 屏幕里的会话、用户操作和界面刷新时机。
CLASS lcl_chat_app DEFINITION FINAL.
  PUBLIC SECTION.
    METHODS open_screen.
    METHODS close.
    METHODS on_action IMPORTING iv_action TYPE string
                                iv_prompt TYPE string OPTIONAL
                                iv_program TYPE string OPTIONAL
                                iv_error TYPE string OPTIONAL
                                iv_draft_action TYPE string OPTIONAL
                                iv_session_id TYPE string OPTIONAL
                                iv_skill_payload TYPE string OPTIONAL
                                iv_skill_etag TYPE string OPTIONAL.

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
    DATA mt_sessions TYPE lcl_chat_store=>ty_entries.
    DATA ms_entry TYPE lcl_chat_store=>ty_entry.
    DATA ms_saved TYPE lcl_chat_session=>ty_snapshot.
    DATA mv_session_list_ok TYPE abap_bool.
    DATA mv_save_error TYPE string.
    DATA mv_skill_panel TYPE string.
    DATA mv_skill_filename TYPE string.
    DATA mv_skill_content TYPE xstring.
    DATA ms_skill_preview TYPE zcl_ai_skill_manager=>ty_result.
    DATA mv_skill_preview_token TYPE sysuuid_c32.

    METHODS initialize_session RETURNING VALUE(rv_error) TYPE string.
    METHODS update_sessions RETURNING VALUE(rv_error) TYPE string.
    METHODS open_latest_session RETURNING VALUE(rv_error) TYPE string.
    METHODS open_saved_session IMPORTING iv_id TYPE sysuuid_c32
                               RETURNING VALUE(rv_error) TYPE string.
    METHODS reset_session.
    METHODS save_transcript IMPORTING iv_copy TYPE abap_bool DEFAULT abap_false.
    METHODS session_action IMPORTING iv_action TYPE string iv_session_id TYPE string
                                     is_draft TYPE lcl_chat_view=>ty_history_options.
    METHODS refresh IMPORTING is_draft TYPE lcl_chat_view=>ty_history_options OPTIONAL.
    METHODS attach_image.
    METHODS upload_local_file IMPORTING iv_title TYPE string iv_filter TYPE string iv_max_bytes TYPE i
      EXPORTING ev_filename TYPE string ev_content TYPE xstring ev_error TYPE string.
    METHODS clear_attachment.
    METHODS skill_action IMPORTING iv_action TYPE string iv_payload TYPE string iv_etag TYPE string.
    METHODS persist_skill_selection IMPORTING it_names TYPE lcl_chat_session=>ty_skill_names
      RETURNING VALUE(rv_error) TYPE string.
    METHODS upload_skill.
    METHODS clear_skill_preview.
    METHODS skill_panel RETURNING VALUE(rs_panel) TYPE lcl_chat_view=>ty_skill_panel.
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
    " 首次进入先显示新会话，历史会话从列表按需打开。
    mv_status = update_sessions( ).
    refresh( ).
  ENDMETHOD.

  METHOD initialize_session.
    DATA lo_next TYPE REF TO lcl_chat_session.
    DATA lx_error TYPE REF TO cx_root.

    " 新客户端完成提示词和工具注册后再替换旧会话。
    " 若模型配置有误，仍可查看旧消息，也可稍后重试。
    TRY.
        CREATE OBJECT lo_next.
        rv_error = lo_next->initialize( is_transcript = ms_saved ).
      CATCH cx_root INTO lx_error.
        rv_error = lx_error->get_text( ).
    ENDTRY.
    IF rv_error IS NOT INITIAL.
      RETURN.
    ENDIF.

    mo_session = lo_next.
    SET HANDLER me->on_progress FOR mo_session.
  ENDMETHOD.

  METHOD update_sessions.
    lcl_chat_store=>read_page( IMPORTING et_entries = DATA(entries) ev_error = rv_error ).
    mv_session_list_ok = boolc( rv_error IS INITIAL ).
    IF mv_session_list_ok = abap_true.
      mt_sessions = entries.
    ENDIF.
  ENDMETHOD.

  METHOD open_latest_session.
    CHECK mt_sessions IS NOT INITIAL.
    " 存储按最后聊天时间倒序返回；置顶只改变左栏展示。
    rv_error = open_saved_session( mt_sessions[ 1 ]-conv_id ).
  ENDMETHOD.

  METHOD open_saved_session.
    lcl_chat_store=>load( EXPORTING iv_id = iv_id
      IMPORTING es_entry = DATA(entry) es_snapshot = DATA(snapshot) ev_error = rv_error ).
    IF rv_error IS INITIAL.
      reset_session( ).
      ms_entry = entry.
      ms_saved = snapshot.
    ENDIF.
  ENDMETHOD.

  METHOD reset_session.
    IF mo_session IS BOUND.
      SET HANDLER me->on_progress FOR mo_session ACTIVATION abap_false.
      FREE mo_session.
    ENDIF.
    CLEAR: ms_entry, ms_saved, mv_history_page, mv_save_error, mv_skill_panel.
    clear_skill_preview( ).
  ENDMETHOD.

  METHOD save_transcript.
    CHECK mo_session IS BOUND.
    DATA(snapshot) = mo_session->get_transcript( ).
    CHECK snapshot-messages IS NOT INITIAL.
    IF iv_copy = abap_false AND snapshot = ms_saved.
      CLEAR mv_save_error.
      RETURN.
    ENDIF.

    DATA(entry) = ms_entry.
    IF iv_copy = abap_true.
      CLEAR entry.
    ENDIF.
    lcl_chat_store=>save( EXPORTING is_snapshot = snapshot IMPORTING ev_error = mv_save_error
                          CHANGING cs_entry = entry ).
    IF mv_save_error IS NOT INITIAL.
      RETURN.
    ENDIF.
    ms_entry = entry.
    ms_saved = snapshot.
    mv_status = update_sessions( ).
  ENDMETHOD.

  METHOD session_action.
    DATA entry TYPE lcl_chat_store=>ty_entry.
    DATA id TYPE sysuuid_c32.
    DATA switched TYPE abap_bool.

    CLEAR mv_status.
    CASE iv_action.
      WHEN 'SESSION_RETRY' OR 'SESSION_COPY'.
        IF mv_save_error IS NOT INITIAL.
          save_transcript( iv_copy = boolc( iv_action = 'SESSION_COPY' ) ).
        ENDIF.
      WHEN 'SESSION_DISCARD'.
        IF mv_save_error IS NOT INITIAL.
          IF ms_entry-conv_id IS INITIAL.
            reset_session( ).
          ELSE.
            mv_status = open_saved_session( ms_entry-conv_id ).
            IF mv_status IS NOT INITIAL.
              " 用户已确认舍弃未保存内容，即使旧存档此刻不可读也可离开。
              reset_session( ).
            ENDIF.
          ENDIF.
        ENDIF.
      WHEN OTHERS.
        IF iv_action = 'CLEAR' AND iv_session_id <> ms_entry-conv_id.
          mv_status = '当前会话已切换，请重新确认要清空的会话。'.
          refresh( is_draft ).
          RETURN.
        ENDIF.
        IF iv_action <> 'NEW' AND iv_action <> 'CLEAR'.
          DATA(normalized) = to_upper( iv_session_id ).
          IF strlen( normalized ) <> 32 OR normalized CN '0123456789ABCDEF'.
            mv_status = '无法识别所选会话。'.
            refresh( is_draft ).
            RETURN.
          ENDIF.
          id = normalized.
        ENDIF.
        IF iv_action = 'SESSION_OPEN' AND id = ms_entry-conv_id.
          refresh( is_draft ).
          RETURN.
        ENDIF.
        IF mv_save_error IS NOT INITIAL AND ( iv_action = 'NEW' OR iv_action = 'CLEAR'
            OR iv_action = 'SESSION_OPEN' OR ( iv_action = 'SESSION_DELETE' AND id = ms_entry-conv_id ) ).
          refresh( is_draft ).
          RETURN.
        ENDIF.

        CASE iv_action.
          WHEN 'NEW'.
            reset_session( ).
            ADD 1 TO mv_session_no.
            mv_status = '新会话已打开。'.
            switched = abap_true.
          WHEN 'SESSION_OPEN'.
            mv_status = open_saved_session( id ).
            switched = boolc( mv_status IS INITIAL ).
          WHEN 'CLEAR' OR 'SESSION_DELETE' OR 'SESSION_PIN' OR 'SESSION_UNPIN'.
            IF iv_action = 'CLEAR' OR id = ms_entry-conv_id.
              entry = ms_entry.
            ELSE.
              READ TABLE mt_sessions WITH KEY conv_id = id INTO entry.
              IF sy-subrc <> 0.
                mv_status = '所选会话已不在列表中，请刷新后重试。'.
                refresh( is_draft ).
                RETURN.
              ENDIF.
            ENDIF.
            IF iv_action = 'SESSION_PIN' OR iv_action = 'SESSION_UNPIN'.
              lcl_chat_store=>set_pinned( EXPORTING is_entry = entry iv_pinned = boolc( iv_action = 'SESSION_PIN' )
                IMPORTING es_entry = DATA(updated) ev_error = mv_status ).
              IF mv_status IS INITIAL AND updated-conv_id = ms_entry-conv_id.
                ms_entry = updated.
              ENDIF.
            ELSE.
              IF entry-conv_id IS NOT INITIAL.
                mv_status = lcl_chat_store=>remove( entry ).
              ENDIF.
              IF mv_status IS INITIAL AND ( iv_action = 'CLEAR' OR id = ms_entry-conv_id ).
                reset_session( ).
                switched = abap_true.
              ENDIF.
            ENDIF.
            IF mv_status IS INITIAL.
              mv_status = update_sessions( ).
              IF mv_status IS INITIAL AND switched = abap_true AND entry-conv_id IS NOT INITIAL.
                mv_status = open_latest_session( ).
              ENDIF.
            ENDIF.
        ENDCASE.
    ENDCASE.

    IF switched = abap_true.
      clear_attachment( ).
      refresh( ).
    ELSE.
      refresh( is_draft ).
    ENDIF.
  ENDMETHOD.

  METHOD on_action.
    DATA lv_prompt TYPE string.
    DATA ls_draft TYPE lcl_chat_view=>ty_history_options.

    " 同步调用模型期间，刷新页面可能处理新的前台事件。
    " 忽略重复发送和切换会话，避免旧回复被写进新会话。
    IF mv_busy = abap_true.
      RETURN.
    ENDIF.
    IF iv_action = 'EXIT'.
      close( ).
      LEAVE PROGRAM.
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
      WHEN 'SKILL_MANAGE' OR 'SKILL_PICK' OR 'SKILL_CLOSE'
        OR 'SKILL_UPLOAD' OR 'SKILL_CANCEL' OR 'SKILL_INSTALL'
        OR 'SKILL_ENABLE' OR 'SKILL_DISABLE' OR 'SKILL_DELETE'
        OR 'SKILL_APPLY' OR 'SKILL_CLEAR'.
        mv_busy = abap_true.
        TRY.
            skill_action( iv_action = iv_action iv_payload = iv_skill_payload iv_etag = iv_skill_etag ).
          CATCH cx_root.
            mv_status = '技能操作暂时无法完成，请重试。'.
        ENDTRY.
        mv_busy = abap_false.
        refresh( ls_draft ).
      WHEN 'NEW' OR 'CLEAR' OR 'SESSION_OPEN' OR 'SESSION_DELETE' OR 'SESSION_PIN' OR 'SESSION_UNPIN'
          OR 'SESSION_RETRY' OR 'SESSION_COPY' OR 'SESSION_DISCARD'.
        session_action( iv_action = iv_action iv_session_id = iv_session_id is_draft = ls_draft ).
      WHEN OTHERS.
        mv_status = '未知操作：' && iv_action.
        refresh( ).
    ENDCASE.
  ENDMETHOD.

  METHOD upload_local_file.
    DATA lt_files TYPE filetable.
    DATA ls_file LIKE LINE OF lt_files.
    DATA lv_selection TYPE i.
    DATA lv_user_action TYPE i.
    DATA lv_path TYPE string.
    DATA lv_size TYPE i.
    DATA lv_uploaded TYPE i.
    DATA lt_binary TYPE solix_tab.
    CLEAR: ev_filename, ev_content, ev_error.

    CALL METHOD cl_gui_frontend_services=>file_open_dialog
      EXPORTING window_title = iv_title file_filter = iv_filter
                multiselection = abap_false
      CHANGING file_table = lt_files rc = lv_selection user_action = lv_user_action
      EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0 OR lv_selection < 0.
      ev_error = '无法打开本地文件选择窗口。'.
      RETURN.
    ENDIF.
    IF lv_user_action = cl_gui_frontend_services=>action_cancel OR lv_selection = 0.
      RETURN.
    ENDIF.
    READ TABLE lt_files INDEX 1 INTO ls_file.
    IF sy-subrc <> 0 OR lv_selection <> 1 OR ls_file-filename IS INITIAL.
      ev_error = '请选择一个文件。'.
      RETURN.
    ENDIF.
    lv_path = ls_file-filename.
    CALL METHOD cl_gui_frontend_services=>file_get_size
      EXPORTING file_name = lv_path IMPORTING file_size = lv_size EXCEPTIONS OTHERS = 1.
    IF sy-subrc = 0.
      CALL METHOD cl_gui_cfw=>flush EXCEPTIONS OTHERS = 1.
    ENDIF.
    IF sy-subrc <> 0 OR lv_size <= 0 OR lv_size > iv_max_bytes.
      ev_error = |无法读取文件大小，或文件为空、超过 { iv_max_bytes } 字节。|.
      RETURN.
    ENDIF.

    CALL METHOD cl_gui_frontend_services=>gui_upload
      EXPORTING filename = lv_path filetype = 'BIN' IMPORTING filelength = lv_uploaded
      CHANGING data_tab = lt_binary EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0 OR lv_uploaded <= 0 OR lv_uploaded > iv_max_bytes OR lv_uploaded <> lv_size.
      ev_error = '无法读取文件，或文件大小已变化。请重新选择。'.
      RETURN.
    ENDIF.
    CALL FUNCTION 'SCMS_BINARY_TO_XSTRING'
      EXPORTING input_length = lv_uploaded IMPORTING buffer = ev_content
      TABLES binary_tab = lt_binary EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0 OR xstrlen( ev_content ) <> lv_uploaded.
      CLEAR ev_content.
      ev_error = '无法读取完整的文件。'.
      RETURN.
    ENDIF.
    " 只保留文件名。本地路径不进入页面、模型或会话记录。
    REPLACE ALL OCCURRENCES OF '\' IN lv_path WITH '/'.
    REPLACE FIRST OCCURRENCE OF REGEX '^.*/' IN lv_path WITH ''.
    ev_filename = lv_path.
  ENDMETHOD.

  METHOD attach_image.
    upload_local_file( EXPORTING iv_title = '选择一张图片（PNG 或 JPEG，最大 2 MiB）'
      iv_filter = 'PNG/JPEG (*.png;*.jpg;*.jpeg)|*.png;*.jpg;*.jpeg|' iv_max_bytes = gc_max_image_bytes
      IMPORTING ev_filename = DATA(lv_name) ev_content = DATA(lv_image) ev_error = DATA(lv_error) ).
    IF lv_error IS NOT INITIAL.
      mv_status = lv_error.
      RETURN.
    ENDIF.
    CHECK lv_image IS NOT INITIAL.
    lcl_chat_session=>validate_image( EXPORTING iv_image = lv_image IMPORTING ev_mime = DATA(lv_mime) ev_error = lv_error ).
    IF lv_error IS NOT INITIAL. mv_status = lv_error. RETURN. ENDIF.

    " 只有通过校验的替换才覆盖旧附件，路径不写入页面或会话。
    mv_image = lv_image.
    mv_image_mime = lv_mime.
    mv_image_name = lv_name.
    mv_image_bytes = xstrlen( lv_image ).
    CLEAR mv_image_context.
    CLEAR mv_status.
  ENDMETHOD.

  METHOD skill_action.
    CLEAR mv_status.
    CASE iv_action.
      WHEN 'SKILL_PICK'.
        mv_skill_panel = 'SELECT'.
        clear_skill_preview( ).
        RETURN.
      WHEN 'SKILL_CLOSE'.
        CLEAR mv_skill_panel.
        clear_skill_preview( ).
        RETURN.
      WHEN 'SKILL_APPLY' OR 'SKILL_CLEAR'.
        IF mv_skill_panel <> 'SELECT'. RETURN. ENDIF.
        DATA names TYPE lcl_chat_session=>ty_skill_names.
        IF iv_action = 'SKILL_APPLY' AND iv_payload IS NOT INITIAL.
          SPLIT iv_payload AT ',' INTO TABLE names.
          DATA(available) = zcl_ai_skill_manager=>list( ).
          IF available-status <> 'OK'. mv_status = available-message. RETURN. ENDIF.
          LOOP AT names INTO DATA(name).
            IF NOT line_exists( available-entries[ skill_id = name ] ).
              mv_status = '所选技能已停用、卸载或不存在，请重新选择。'. RETURN.
            ENDIF.
          ENDLOOP.
        ENDIF.
        DATA(selector) = mo_session.
        IF selector IS NOT BOUND. selector = NEW lcl_chat_session( ). ENDIF.
        DATA(previous) = selector->get_selected_skills( ).
        mv_status = selector->set_selected_skills( names ).
        IF mv_status IS NOT INITIAL. RETURN. ENDIF.
        DATA(selected) = selector->get_selected_skills( ).
        mv_status = persist_skill_selection( selected ).
        IF mv_status IS NOT INITIAL.
          DATA(rollback_error) = selector->set_selected_skills( previous ).
          IF rollback_error IS NOT INITIAL. mv_status = mv_status && ` ` && rollback_error. ENDIF.
          RETURN.
        ENDIF.
        CLEAR mv_skill_panel.
        mv_status = COND #( WHEN selected IS INITIAL THEN '已清空本会话技能。' ELSE '本会话技能已更新。' ).
        RETURN.
    ENDCASE.

    " 管理操作不依赖页面隐藏按钮。每次处理都在后端重新检查权限。
    IF zcl_ai_skill_manager=>can_manage( ) <> abap_true.
      clear_skill_preview( ).
      CLEAR mv_skill_panel.
      mv_status = '当前账号没有技能管理权限。'.
      RETURN.
    ENDIF.
    IF iv_action = 'SKILL_MANAGE'.
      mv_skill_panel = 'ADMIN'.
      RETURN.
    ENDIF.
    CHECK mv_skill_panel = 'ADMIN'.
    DATA outcome TYPE zcl_ai_skill_manager=>ty_result.
    CASE iv_action.
      WHEN 'SKILL_UPLOAD'.
        upload_skill( ). RETURN.
      WHEN 'SKILL_CANCEL'.
        clear_skill_preview( ). RETURN.
      WHEN 'SKILL_INSTALL'.
        IF mv_skill_preview_token IS INITIAL OR iv_etag <> mv_skill_preview_token OR mv_skill_content IS INITIAL.
          mv_status = '技能预览已失效，请重新上传后确认。'. RETURN.
        ENDIF.
        outcome = zcl_ai_skill_manager=>replace( filename = mv_skill_filename content = mv_skill_content
          expected_etag = ms_skill_preview-entry-etag ).
        IF outcome-status = 'OK' OR outcome-status = 'CONFLICT'. clear_skill_preview( ). ENDIF.
      WHEN 'SKILL_ENABLE' OR 'SKILL_DISABLE' OR 'SKILL_DELETE'.
        FIND REGEX '^[0-9A-Fa-f]{32}$' IN iv_etag.
        IF sy-subrc <> 0 OR strlen( iv_etag ) <> 32.
          mv_status = '技能版本无效，请重新打开管理页面。'. RETURN.
        ENDIF.
        DATA(etag) = CONV sysuuid_c32( iv_etag ).
        IF iv_action = 'SKILL_DELETE'.
          outcome = zcl_ai_skill_manager=>delete( skill_id = iv_payload expected_etag = etag ).
        ELSE.
          outcome = zcl_ai_skill_manager=>set_enabled( skill_id = iv_payload expected_etag = etag
            enabled = boolc( iv_action = 'SKILL_ENABLE' ) ).
        ENDIF.
      WHEN OTHERS.
        RETURN.
    ENDCASE.
    mv_status = outcome-message.
    IF outcome-status <> 'OK'.
      IF mv_status IS INITIAL. mv_status = '技能操作未完成。'. ENDIF.
      RETURN.
    ENDIF.
    IF mv_status IS INITIAL.
      CASE iv_action.
        WHEN 'SKILL_INSTALL'. mv_status = '技能已保存。'.
        WHEN 'SKILL_ENABLE'. mv_status = '技能已启用。'.
        WHEN 'SKILL_DISABLE'. mv_status = '技能已停用。'.
        WHEN 'SKILL_DELETE'. mv_status = '技能已卸载。'.
      ENDCASE.
    ENDIF.
  ENDMETHOD.

  METHOD persist_skill_selection.
    CHECK it_names <> ms_saved-selected_skills.
    IF ms_entry-conv_id IS NOT INITIAL.
      lcl_chat_store=>set_selected_skills( EXPORTING is_entry = ms_entry it_names = it_names
        IMPORTING es_entry = DATA(updated) ev_error = rv_error ).
      IF rv_error IS NOT INITIAL. RETURN. ENDIF.
      ms_entry = updated.
      READ TABLE mt_sessions ASSIGNING FIELD-SYMBOL(<entry>) WITH KEY conv_id = updated-conv_id.
      IF sy-subrc = 0. <entry> = updated. ENDIF.
    ENDIF.
    ms_saved-selected_skills = it_names.
  ENDMETHOD.

  METHOD upload_skill.
    upload_local_file( EXPORTING iv_title = '选择 SKILL.md（UTF-8，最大 64 KiB）'
      iv_filter = '技能定义 (SKILL.md)|SKILL.md|' iv_max_bytes = zcl_ai_skill_manager=>gc_max_bytes
      IMPORTING ev_filename = DATA(filename) ev_content = DATA(content) ev_error = mv_status ).
    IF mv_status IS NOT INITIAL. clear_skill_preview( ). RETURN. ENDIF.
    CHECK content IS NOT INITIAL.
    clear_skill_preview( ).
    DATA(preview) = zcl_ai_skill_manager=>preview( filename = filename content = content ).
    IF preview-status <> 'OK'. mv_status = preview-message. RETURN. ENDIF.
    TRY.
        mv_skill_preview_token = cl_system_uuid=>create_uuid_c32_static( ).
      CATCH cx_uuid_error.
        mv_status = '无法创建技能预览，请重新上传。'. RETURN.
    ENDTRY.
    mv_skill_filename = filename.
    mv_skill_content = content.
    ms_skill_preview = preview.
  ENDMETHOD.

  METHOD clear_skill_preview.
    CLEAR: mv_skill_filename, mv_skill_content, ms_skill_preview, mv_skill_preview_token.
  ENDMETHOD.

  METHOD skill_panel.
    rs_panel-mode = mv_skill_panel.
    rs_panel-can_manage = zcl_ai_skill_manager=>can_manage( ).
    IF mo_session IS BOUND.
      rs_panel-selection = mo_session->get_selected_skills( ).
    ELSE.
      rs_panel-selection = ms_saved-selected_skills.
    ENDIF.
    CHECK mv_skill_panel IS NOT INITIAL.
    DATA(admin) = CONV abap_bool( boolc( mv_skill_panel = 'ADMIN' ) ).
    IF admin = abap_true AND rs_panel-can_manage <> abap_true.
      rs_panel-list_error = '当前账号没有技能管理权限。'. RETURN.
    ENDIF.
    DATA(catalog) = zcl_ai_skill_manager=>list( admin = admin ).
    IF catalog-status = 'OK'.
      LOOP AT catalog-entries INTO DATA(entry).
        APPEND INITIAL LINE TO rs_panel-entries ASSIGNING FIELD-SYMBOL(<skill>).
        MOVE-CORRESPONDING entry TO <skill>.
      ENDLOOP.
    ELSE.
      rs_panel-list_error = catalog-message.
    ENDIF.
    IF admin = abap_true AND mv_skill_preview_token IS NOT INITIAL.
      MOVE-CORRESPONDING ms_skill_preview-entry TO rs_panel-preview.
      rs_panel-preview_markdown = ms_skill_preview-markdown.
      rs_panel-preview_token = mv_skill_preview_token.
    ENDIF.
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
    DATA lv_sent TYPE abap_bool.

    mv_busy = abap_true.
    CLEAR mv_history_page.
    lv_question = iv_prompt.
    TRY.
        IF mo_session IS NOT BOUND.
          " 新会话或刚打开存档时，在发送消息前初始化模型客户端。
          mv_status = initialize_session( ).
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
              lv_sent = abap_true.
              clear_attachment( ).
              save_transcript( ).
            ENDIF.
            DATA(skill_notice) = mo_session->get_skill_notice( ).
            IF lv_sent = abap_false.
              DATA(selection_error) = persist_skill_selection( mo_session->get_selected_skills( ) ).
              IF selection_error IS NOT INITIAL. mv_status = mv_status && ` ` && selection_error. ENDIF.
            ENDIF.
            IF skill_notice IS NOT INITIAL.
              IF mv_status IS NOT INITIAL. mv_status = mv_status && ` `. ENDIF.
              mv_status = mv_status && skill_notice.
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
    IF lv_sent = abap_true.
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
    DATA lv_status TYPE string.

    IF mv_open = abap_false.
      RETURN.
    ENDIF.
    TRY.
        IF mo_session IS BOUND.
          lt_messages = mo_session->get_messages( ).
          lv_tools = mo_session->registered_tools.
        ELSE.
          lt_messages = lcl_chat_session=>transcript_messages( ms_saved ).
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
        LOOP AT mt_sessions INTO DATA(entry).
          APPEND INITIAL LINE TO ls_history-sessions ASSIGNING FIELD-SYMBOL(<session>).
          MOVE-CORRESPONDING entry TO <session>.
        ENDLOOP.
        ls_history-session_id = ms_entry-conv_id.
        ls_history-session_list_ok = mv_session_list_ok.
        ls_history-save_failed = boolc( mv_save_error IS NOT INITIAL ).
        ls_history-skills = skill_panel( ).
        lv_status = mv_status.
        IF mv_save_error IS NOT INITIAL.
          IF lv_status IS NOT INITIAL.
            lv_status = lv_status && ` `.
          ENDIF.
          lv_status = lv_status && '会话未保存。' && mv_save_error.
        ELSEIF lv_status IS INITIAL AND mo_session IS NOT BOUND AND ms_saved-interrupted = abap_true.
          lv_status = '上次查证在暂停时归档。如需继续，请重新提交问题。'.
        ENDIF.
        PERFORM display_view USING lt_messages mv_session_no lv_status lv_tools ls_history CHANGING lv_error.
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
    reset_session( ).
    PERFORM close_view.
    clear_attachment( ).
    CLEAR: mv_open, mv_busy, mt_sessions, mv_session_list_ok.
  ENDMETHOD.
ENDCLASS.
