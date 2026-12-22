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
                                iv_file_id TYPE string OPTIONAL
                                iv_skill_payload TYPE string OPTIONAL
                                iv_skill_etag TYPE string OPTIONAL
                                iv_view_token TYPE string OPTIONAL
                                iv_entry_new TYPE abap_bool OPTIONAL
                                iv_ticket TYPE string OPTIONAL
                                iv_font_scale TYPE i OPTIONAL
                                iv_chat_mode TYPE string OPTIONAL
                                iv_mode_revision TYPE i OPTIONAL
                                iv_review_mode TYPE string OPTIONAL.
    " aRFC 只允许公开的回调方法。该方法只接收和暂存结果。
    METHODS receive_run IMPORTING p_task TYPE clike.

  PRIVATE SECTION.
    CONSTANTS gc_dispatch_wait TYPE p LENGTH 3 DECIMALS 2 VALUE '0.05'.
    CONSTANTS gc_deep_reconnect_limit TYPE i VALUE 2.
    DATA mv_open TYPE abap_bool.
    DATA mv_session_no TYPE i VALUE 1.
    DATA mv_status     TYPE string.
    DATA mv_busy       TYPE abap_bool.
    DATA mv_history_page TYPE i.
    DATA mt_attachments TYPE lcl_chat_vision=>ty_files.
    DATA mv_image_bytes TYPE i.
    DATA mv_image_context TYPE string.
    DATA mt_sessions TYPE lcl_chat_store=>ty_entries.
    DATA ms_entry TYPE lcl_chat_store=>ty_entry.
    DATA ms_saved TYPE lcl_chat_session=>ty_snapshot.
    DATA mv_session_list_ok TYPE abap_bool.
    DATA mv_save_error TYPE string.
    DATA mv_skill_panel TYPE string.
    DATA mv_skill_content TYPE xstring.
    DATA ms_skill_preview TYPE zcl_ai_skill_manager=>ty_result.
    DATA mv_skill_preview_token TYPE sysuuid_c32.
    DATA mv_skill_scope TYPE c LENGTH 1 VALUE 'P'.
    DATA mv_skill_owner TYPE syuname.
    DATA mv_skill_keyword TYPE string.
    DATA mv_skill_state TYPE string.
    DATA mv_skill_after TYPE string.
    DATA mv_skill_editor TYPE string.
    DATA mv_skill_edit_id TYPE string.
    DATA mv_skill_edit_etag TYPE sysuuid_c32.
    DATA mt_muted_deployments TYPE lcl_chat_session=>ty_skill_names.
    DATA ms_skill_publish TYPE zcl_ai_skill_manager=>ty_result.
    DATA mv_skill_publish_token TYPE sysuuid_c32.
    DATA mv_view_token TYPE sysuuid_c32.
    DATA mv_entry_new_pending TYPE abap_bool.
    DATA mv_send_ticket TYPE sysuuid_c32.
    DATA mv_ticket_used TYPE abap_bool.
    DATA mv_font_scale TYPE i VALUE 100.
    DATA mv_deep_mode TYPE abap_bool.
    DATA mv_review_enabled TYPE abap_bool.
    DATA mv_mode_revision TYPE i.
    DATA mv_paused TYPE abap_bool.
    DATA mv_retry_available TYPE abap_bool.
    DATA mv_worker_task TYPE sysuuid_c32.
    DATA mv_request_id TYPE sysuuid_c32.
    DATA mv_paused_request_id TYPE sysuuid_c32.
    DATA mv_request_ready TYPE abap_bool.
    DATA mv_worker_response TYPE xstring.
    DATA mv_worker_error TYPE string.
    DATA mv_worker_interrupted TYPE abap_bool.
    DATA mv_deep_task_id TYPE sysuuid_c32.
    DATA mv_progress_id TYPE sysuuid_c32.
    DATA ms_run_log TYPE zcl_ai_chat_async_pipe=>ty_run_log.
    DATA mt_run_logs TYPE zcl_ai_chat_async_pipe=>ty_run_logs.
    DATA mv_deep_reconnects TYPE i.
    DATA mv_reconnect_pending TYPE abap_bool.
    DATA mv_link_task TYPE sysuuid_c32.
    DATA mv_link_restored TYPE abap_bool.
    DATA mv_run_prompt TYPE string.
    DATA mv_run_review_enabled TYPE abap_bool.
    DATA mt_run_skills TYPE lcl_chat_session=>ty_skill_names.
    DATA mv_run_skill_snapshot_json TYPE string.
    DATA mv_run_skill_notice TYPE string.
    DATA ms_run_base TYPE lcl_chat_session=>ty_snapshot.
    DATA mt_run_base_messages TYPE zllm_msgs.
    DATA ms_live_snapshot TYPE lcl_chat_session=>ty_snapshot.
    DATA mt_live_messages TYPE zllm_msgs.
    DATA mv_reuse_open TYPE abap_bool.
    DATA mv_reuse_dialog TYPE abap_bool.
    DATA mv_reuse_focus TYPE string.
    DATA mv_reuse_detail TYPE sysuuid_c32.
    DATA ms_reuse_draft TYPE zcl_ai_reuse_requests=>ty_draft.
    METHODS reuse_action IMPORTING action TYPE string payload TYPE string
      token TYPE string draft TYPE lcl_chat_view=>ty_history_options.
    METHODS save_local_file IMPORTING blob TYPE zcl_ai_chat_files=>ty_blob.
    DATA mv_registered_tools TYPE string.

    METHODS update_sessions RETURNING VALUE(rv_error) TYPE string.
    METHODS open_latest_session RETURNING VALUE(rv_error) TYPE string.
    METHODS open_saved_session IMPORTING iv_id TYPE sysuuid_c32
                               RETURNING VALUE(rv_error) TYPE string.
    METHODS reset_session.
    METHODS save_transcript IMPORTING iv_copy TYPE abap_bool DEFAULT abap_false.
    METHODS session_action IMPORTING iv_action TYPE string iv_session_id TYPE string
                                     is_draft TYPE lcl_chat_view=>ty_history_options
                                     iv_entry_new TYPE abap_bool.
    METHODS refresh IMPORTING is_draft TYPE lcl_chat_view=>ty_history_options OPTIONAL
                              iv_patch TYPE string OPTIONAL
                              iv_entry_new TYPE abap_bool OPTIONAL
                    PREFERRED PARAMETER is_draft.
    METHODS attach_files.
    METHODS upload_local_file IMPORTING iv_title TYPE string iv_filter TYPE string iv_max_bytes TYPE i
      EXPORTING ev_filename TYPE string ev_content TYPE xstring ev_error TYPE string.
    METHODS read_local_file IMPORTING path TYPE string max_bytes TYPE i
      EXPORTING filename TYPE string content TYPE xstring error TYPE string.
    METHODS clear_attachment.
    METHODS download_file IMPORTING iv_file TYPE string.
    METHODS skill_action IMPORTING iv_action TYPE string iv_payload TYPE string iv_etag TYPE string.
    METHODS change_deployment_selection IMPORTING iv_skill_id TYPE string iv_active TYPE abap_bool.
    METHODS persist_skill_selection IMPORTING it_names TYPE lcl_chat_session=>ty_skill_names
      it_muted_deployments TYPE lcl_chat_session=>ty_skill_names OPTIONAL
      RETURNING VALUE(rv_error) TYPE string.
    METHODS upload_skill.
    METHODS clear_skill_preview.
    METHODS preview_skill IMPORTING iv_content TYPE xstring.
    METHODS skill_page RETURNING VALUE(rs_page) TYPE zcl_ai_skill_manager=>ty_result.
    METHODS skill_panel RETURNING VALUE(rs_panel) TYPE lcl_chat_view=>ty_skill_panel.
    METHODS send_prompt IMPORTING iv_prompt TYPE string iv_deep TYPE abap_bool iv_review_enabled TYPE abap_bool.
    METHODS apply_chat_mode IMPORTING iv_deep TYPE abap_bool iv_revision TYPE i iv_review_enabled TYPE abap_bool
      RETURNING VALUE(rv_error) TYPE string.
    METHODS run_action IMPORTING iv_action TYPE string.
    METHODS register_deep RETURNING VALUE(rv_error) TYPE string.
    METHODS restore_deep_link.
    METHODS poll_deep_link IMPORTING iv_refresh TYPE abap_bool DEFAULT abap_true.
    METHODS apply_deep_link IMPORTING link TYPE zcl_ai_chat_async_pipe=>ty_deep_link.
    METHODS launch_run IMPORTING iv_prompt TYPE string
                                 iv_new_turn TYPE abap_bool DEFAULT abap_true
                                 iv_recover TYPE abap_bool DEFAULT abap_false
                                 iv_finish_checkpoint TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(rv_error) TYPE string.
    METHODS poll_run.
    METHODS collect_run_progress RETURNING VALUE(changed) TYPE abap_bool.
    METHODS archive_run_log.
    METHODS apply_run_result.
    METHODS launch_deep_recovery RETURNING VALUE(rv_error) TYPE string.
    METHODS finish_deep_failure IMPORTING iv_error TYPE string.
    METHODS close_worker.
    METHODS finish_ticket.
    METHODS finish_failed_resume IMPORTING iv_error TYPE string OPTIONAL.
    METHODS quick_prompt IMPORTING iv_program TYPE string
                                   iv_detail TYPE string
                         EXPORTING ev_prompt TYPE string
                                   ev_error TYPE string.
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
    mv_font_scale = lcl_chat_store=>get_font_scale( ).
    mv_status = update_sessions( ).
    refresh( iv_entry_new = CONV abap_bool( boolc( mv_status IS INITIAL ) ) ).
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
      IMPORTING es_entry = DATA(entry) es_snapshot = DATA(snapshot) ev_error = rv_error
        et_run_logs = DATA(run_logs) et_muted_deployments = DATA(muted) ).
    IF rv_error IS INITIAL.
      reset_session( ).
      ms_entry = entry.
      ms_saved = snapshot.
      ms_live_snapshot = snapshot.
      mv_deep_mode = entry-deep_mode.
      mv_review_enabled = entry-review_enabled.
      mt_run_logs = run_logs.
      mt_muted_deployments = muted.
      restore_deep_link( ).
    ENDIF.
  ENDMETHOD.

  METHOD reset_session.
    IF mv_busy = abap_false AND mv_link_task IS INITIAL. zcl_ai_chat_async_pipe=>clear_progress( mv_progress_id ). ENDIF.
    close_worker( ).
    CLEAR: ms_entry, ms_saved, mv_history_page, mv_save_error, mv_skill_panel, mv_deep_mode, mv_review_enabled,
      mt_muted_deployments,
      mv_skill_owner, mv_skill_keyword, mv_skill_state, mv_skill_after.
    mv_skill_scope = 'P'.
    CLEAR: mv_reuse_open, mv_reuse_dialog, mv_reuse_focus, mv_reuse_detail, ms_reuse_draft.
    CLEAR: mt_live_messages, ms_live_snapshot, mv_registered_tools,
      mv_paused, mv_paused_request_id, mv_retry_available,
      mv_deep_task_id, mv_deep_reconnects, mv_reconnect_pending, mv_link_task, mv_link_restored,
      mv_progress_id, ms_run_log, mt_run_logs,
      mv_run_prompt, mv_run_review_enabled, mt_run_skills, mv_run_skill_snapshot_json, mv_run_skill_notice, ms_run_base, mt_run_base_messages.
    clear_skill_preview( ).
  ENDMETHOD.

  METHOD save_transcript.
    DATA(snapshot) = ms_live_snapshot.
    CHECK snapshot-messages IS NOT INITIAL.
    IF iv_copy = abap_false AND snapshot = ms_saved.
      CLEAR mv_save_error.
      RETURN.
    ENDIF.

    DATA(entry) = ms_entry.
    IF iv_copy = abap_true.
      CLEAR entry.
    ENDIF.
    IF entry-conv_id IS INITIAL.
      entry-deep_mode = mv_deep_mode.
      entry-review_enabled = mv_review_enabled.
    ENDIF.
    DATA(source) = COND sysuuid_c32( WHEN iv_copy = abap_true THEN ms_entry-conv_id ).
    DATA muted TYPE lcl_chat_session=>ty_skill_names.
    IF iv_copy = abap_false. muted = mt_muted_deployments. ENDIF.
    lcl_chat_store=>save( EXPORTING is_snapshot = snapshot it_run_logs = mt_run_logs iv_file_source = source
                          it_muted_deployments = muted
                          IMPORTING ev_error = mv_save_error
                          CHANGING cs_entry = entry ).
    IF mv_save_error IS NOT INITIAL.
      RETURN.
    ENDIF.
    ms_entry = entry.
    ms_saved = snapshot.
    mt_muted_deployments = muted.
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
            DATA(restore_error) = open_saved_session( ms_entry-conv_id ).
            IF restore_error IS NOT INITIAL.
              " 用户已确认舍弃未保存内容，即使旧存档此刻不可读也可离开。
              reset_session( ).
              mv_status = restore_error.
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
            IF iv_entry_new = abap_false.
              ADD 1 TO mv_session_no.
              mv_status = '新会话已打开。'.
            ENDIF.
            switched = abap_true.
          WHEN 'SESSION_OPEN'.
            DATA(open_error) = open_saved_session( id ).
            IF open_error IS NOT INITIAL. mv_status = open_error. ENDIF.
            switched = boolc( open_error IS INITIAL ).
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
                DATA(latest_error) = open_latest_session( ).
                IF latest_error IS NOT INITIAL. mv_status = latest_error. ENDIF.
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

    IF iv_action = 'EXIT'.
      close( ).
      LEAVE PROGRAM.
    ENDIF.
    IF iv_action = 'FILE_DOWNLOAD'.
      CHECK mv_open = abap_true AND mv_view_token IS NOT INITIAL AND iv_view_token = mv_view_token.
      download_file( iv_file_id ).
      RETURN.
    ENDIF.
    DATA(is_send) = CONV abap_bool( boolc( iv_action = 'SEND' OR iv_action = 'Q2' ) ).
    DATA(is_run) = CONV abap_bool( boolc( iv_action = 'RUN_POLL' OR iv_action = 'RUN_RETRY'
      OR iv_action = 'RUN_CONTINUE' OR iv_action = 'RUN_FINISH' ) ).
    IF iv_entry_new = abap_true.
      " 只接受当前首屏的一次空新建，迟到请求不能切走用户已经开始的会话。
      CHECK iv_action = 'NEW' AND mv_open = abap_true AND mv_entry_new_pending = abap_true
        AND mv_view_token IS NOT INITIAL AND iv_view_token = mv_view_token
        AND iv_error IS INITIAL AND iv_prompt IS INITIAL AND iv_program IS INITIAL
        AND ( iv_draft_action IS INITIAL OR iv_draft_action = 'SEND' )
        AND mv_image_bytes = 0 AND ms_entry-conv_id IS INITIAL.
    ELSEIF is_send = abap_true OR is_run = abap_true OR iv_action = 'FONT_SCALE'
      OR iv_action = 'CHAT_MODE' OR iv_action CP 'SKILL_*' OR iv_action CP 'REUSE_*'.
      CHECK mv_open = abap_true AND mv_view_token IS NOT INITIAL AND iv_view_token = mv_view_token.
    ELSEIF iv_view_token IS NOT INITIAL.
      CHECK iv_view_token = mv_view_token.
    ENDIF.
    CLEAR mv_entry_new_pending.

    " 两项偏好共用同一页面修订号。发送时使用随表单提交的值，即使新一轮切换已先到达。
    DATA(review_enabled) = mv_review_enabled.
    IF iv_review_mode IS NOT INITIAL. review_enabled = boolc( iv_review_mode = 'on' ). ENDIF.
    IF iv_action = 'CHAT_MODE'.
      CHECK iv_chat_mode = 'normal' OR iv_chat_mode = 'deep'.
      CHECK iv_review_mode IS INITIAL OR iv_review_mode = 'on' OR iv_review_mode = 'off'.
      DATA(mode_error) = apply_chat_mode( iv_deep = boolc( iv_chat_mode = 'deep' )
        iv_revision = iv_mode_revision iv_review_enabled = review_enabled ).
      IF mode_error IS NOT INITIAL. MESSAGE mode_error TYPE 'S' DISPLAY LIKE 'E'. ENDIF.
      RETURN.
    ENDIF.
    IF iv_action = 'FONT_SCALE'.
      DATA(font_error) = lcl_chat_store=>save_font_scale( iv_font_scale ).
      IF font_error IS INITIAL.
        " 浏览器已切换字号，保存成功后无需让 HTML Viewer 装载回执页面。
        mv_font_scale = iv_font_scale.
      ELSEIF mv_busy = abap_false.
        DATA(previous_status) = mv_status.
        mv_status = font_error.
        refresh( iv_patch = 'FONT' ).
        mv_status = previous_status.
      ENDIF.
      RETURN.
    ENDIF.
    IF is_run = abap_true.
      CHECK mv_ticket_used = abap_true AND mv_send_ticket IS NOT INITIAL AND iv_ticket = mv_send_ticket.
      run_action( iv_action ).
      RETURN.
    ENDIF.

    " 查证期间只接受该请求的轮询、续跑和结束；会话、技能和附件不可切换。
    CHECK mv_busy = abap_false AND mv_paused = abap_false AND mv_retry_available = abap_false.
    DATA(deep) = mv_deep_mode.
    IF is_send = abap_true.
      CHECK mv_send_ticket IS NOT INITIAL AND iv_ticket = mv_send_ticket AND mv_ticket_used = abap_false.
      IF mv_skill_panel IS NOT INITIAL OR mv_reuse_open = abap_true.
        mv_status = '请关闭管理面板后再发送。'.
        refresh( iv_patch = 'STATUS' ).
        RETURN.
      ENDIF.
      IF iv_chat_mode IS NOT INITIAL OR iv_review_mode IS NOT INITIAL.
        IF ( iv_chat_mode IS NOT INITIAL AND iv_chat_mode <> 'normal' AND iv_chat_mode <> 'deep' )
          OR ( iv_review_mode IS NOT INITIAL AND iv_review_mode <> 'on' AND iv_review_mode <> 'off' ).
          mv_status = '无法识别查证模式，请重新选择。'.
          refresh( iv_patch = 'STATUS' ).
          RETURN.
        ENDIF.
        IF iv_chat_mode IS NOT INITIAL. deep = boolc( iv_chat_mode = 'deep' ). ENDIF.
        mode_error = apply_chat_mode( iv_deep = deep iv_revision = iv_mode_revision iv_review_enabled = review_enabled ).
        IF mode_error IS NOT INITIAL.
          mv_status = mode_error.
          refresh( iv_patch = 'STATUS' ).
          RETURN.
        ENDIF.
      ENDIF.
    ENDIF.
    ls_draft-draft_prompt = iv_prompt.
    ls_draft-draft_program = iv_program.
    ls_draft-draft_action = iv_draft_action.
    IF iv_action = 'Q2'.
      ls_draft-draft_action = iv_action.
    ENDIF.
    IF iv_error IS NOT INITIAL.
      mv_status = iv_error.
      IF is_send = abap_true.
        refresh( iv_patch = 'STATUS' ).
      ELSE.
        refresh( ls_draft ).
      ENDIF.
      RETURN.
    ENDIF.

    IF iv_action CP 'REUSE_*'.
      reuse_action( action = iv_action payload = iv_skill_payload token = iv_skill_etag draft = ls_draft ).
      RETURN.
    ENDIF.
    IF iv_action = 'SKILL_MANAGE' OR iv_action = 'SKILL_PICK'. CLEAR mv_reuse_open. ENDIF.

    CASE iv_action.
      WHEN 'SEND'.
        FIND REGEX '[^[:space:]]' IN iv_prompt.
        IF sy-subrc <> 0 AND mv_image_bytes = 0.
          mv_status = '没有收到输入内容。'.
          refresh( iv_patch = 'STATUS' ).
        ELSEIF mv_image_bytes = 0 AND zcl_ai_reuse_requests=>wants_dialog_skill( iv_prompt ) = abap_true.
          CLEAR ls_draft-draft_prompt.
          reuse_action( action = 'REUSE_FROM_CHAT' payload = iv_prompt token = '' draft = ls_draft ).
        ELSE.
          send_prompt( iv_prompt = iv_prompt iv_deep = deep iv_review_enabled = review_enabled ).
        ENDIF.
      WHEN 'Q2'.
        quick_prompt( EXPORTING iv_program = iv_program iv_detail = iv_prompt
                      IMPORTING ev_prompt = lv_prompt ev_error = mv_status ).
        IF mv_status IS INITIAL.
          send_prompt( iv_prompt = lv_prompt iv_deep = deep iv_review_enabled = review_enabled ).
        ELSE.
          refresh( iv_patch = 'STATUS' ).
        ENDIF.
      WHEN 'IMAGE_ATTACH'.
        mv_busy = abap_true.
        TRY.
            attach_files( ).
          CATCH cx_root.
            mv_status = '无法读取所选附件。'.
        ENDTRY.
        mv_busy = abap_false.
        refresh( ls_draft ).
      WHEN 'IMAGE_REMOVE'.
        IF iv_session_id IS INITIAL.
          clear_attachment( ).
        ELSEIF strlen( iv_session_id ) = 1 AND iv_session_id CO '1234'.
          DATA(index) = CONV i( iv_session_id ).
          READ TABLE mt_attachments INDEX index INTO DATA(removed).
          IF sy-subrc = 0.
            DELETE mt_attachments INDEX index.
            SUBTRACT removed-size FROM mv_image_bytes.
          ENDIF.
        ENDIF.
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
        OR 'SKILL_APPLY' OR 'SKILL_CLEAR' OR 'SKILL_FILTER' OR 'SKILL_NEXT' OR 'SKILL_FIRST'
        OR 'SKILL_APPLY_DEPLOYED' OR 'SKILL_MUTE_DEPLOYED' OR 'SKILL_REVIEW' OR 'SKILL_EDIT' OR 'SKILL_PUBLISH_PREVIEW'
        OR 'SKILL_PUBLISH' OR 'SKILL_DEPLOY_A' OR 'SKILL_DEPLOY_M' OR 'SKILL_REVOKE'.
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
        session_action( iv_action = iv_action iv_session_id = iv_session_id is_draft = ls_draft
                        iv_entry_new = iv_entry_new ).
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
    read_local_file( EXPORTING path = CONV string( ls_file-filename ) max_bytes = iv_max_bytes
      IMPORTING filename = ev_filename content = ev_content error = ev_error ).
  ENDMETHOD.

  METHOD read_local_file.
    CLEAR: filename, content, error.
    DATA lv_size TYPE i.
    DATA lv_uploaded TYPE i.
    DATA lt_binary TYPE solix_tab.
    CALL METHOD cl_gui_frontend_services=>file_get_size
      EXPORTING file_name = path IMPORTING file_size = lv_size EXCEPTIONS OTHERS = 1.
    IF sy-subrc = 0.
      CALL METHOD cl_gui_cfw=>flush EXCEPTIONS OTHERS = 1.
    ENDIF.
    IF sy-subrc <> 0 OR lv_size <= 0 OR lv_size > max_bytes.
      error = |无法读取文件大小，或文件为空、超过可用的 { max_bytes } 字节。|.
      RETURN.
    ENDIF.

    CALL METHOD cl_gui_frontend_services=>gui_upload
      EXPORTING filename = path filetype = 'BIN' IMPORTING filelength = lv_uploaded
      CHANGING data_tab = lt_binary EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0 OR lv_uploaded <= 0 OR lv_uploaded > max_bytes OR lv_uploaded <> lv_size.
      error = '无法读取文件，或文件大小已变化。请重新选择。'.
      RETURN.
    ENDIF.
    CALL FUNCTION 'SCMS_BINARY_TO_XSTRING'
      EXPORTING input_length = lv_uploaded IMPORTING buffer = content
      TABLES binary_tab = lt_binary EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0 OR xstrlen( content ) <> lv_uploaded.
      CLEAR content.
      error = '无法读取完整的文件。'.
      RETURN.
    ENDIF.
    " 只保留文件名。本地路径不进入页面、模型或会话记录。
    filename = path.
    REPLACE ALL OCCURRENCES OF '\' IN filename WITH '/'.
    REPLACE FIRST OCCURRENCE OF REGEX '^.*/' IN filename WITH ''.
  ENDMETHOD.

  METHOD attach_files.
    IF lines( mt_attachments ) >= lcl_chat_vision=>gc_max_files OR mv_image_bytes >= lcl_chat_vision=>gc_max_batch_bytes.
      mv_status = '附件已达上限，请先移除一个文件。'.
      RETURN.
    ENDIF.
    DATA selection TYPE i.
    DATA user_action TYPE i.
    DATA paths TYPE filetable.
    DATA(filter) = '支持的文件|*.png;*.jpg;*.jpeg;*.webp;*.bmp;*.gif;*.pdf;*.docx;*.xlsx;*.pptx;'
      && '*.txt;*.csv;*.tsv;*.md;*.json;*.xml;*.log;*.abap;*.sql|'.
    CALL METHOD cl_gui_frontend_services=>file_open_dialog
      EXPORTING window_title = '添加附件（可多选，最多 4 个，合计 4 MiB）'
                file_filter = filter multiselection = abap_true
      CHANGING file_table = paths rc = selection user_action = user_action EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0 OR selection < 0.
      mv_status = '无法打开本地文件选择窗口。'. RETURN.
    ENDIF.
    IF user_action = cl_gui_frontend_services=>action_cancel OR selection = 0. RETURN. ENDIF.
    IF lines( paths ) <> selection OR lines( mt_attachments ) + selection > lcl_chat_vision=>gc_max_files.
      mv_status = '每次提问最多可附加 4 个文件。'. RETURN.
    ENDIF.
    DATA added TYPE lcl_chat_vision=>ty_files.
    DATA(total) = mv_image_bytes.
    LOOP AT paths INTO DATA(path).
      DATA(file) = VALUE lcl_chat_vision=>ty_file( ).
      DATA(max_bytes) = nmin( val1 = lcl_chat_vision=>gc_max_file_bytes
                             val2 = lcl_chat_vision=>gc_max_batch_bytes - total ).
      read_local_file( EXPORTING path = CONV string( path-filename ) max_bytes = max_bytes
        IMPORTING filename = file-name content = file-bytes error = DATA(error) ).
      IF error IS NOT INITIAL. mv_status = error. RETURN. ENDIF.
      IF lcl_chat_vision=>supported_file( file-name ) = abap_false.
        mv_status = '附件格式不在支持范围内，或文件名过长。'. RETURN.
      ENDIF.
      file-size = xstrlen( file-bytes ).
      ADD file-size TO total.
      APPEND file TO added.
    ENDLOOP.
    " 本次选择全部通过后再加入，失败时保留之前已选的附件。
    APPEND LINES OF added TO mt_attachments.
    mv_image_bytes = total.
    CLEAR mv_image_context.
    CLEAR mv_status.
  ENDMETHOD.

  METHOD skill_action.
    CLEAR mv_status.
    IF iv_action = 'SKILL_PICK' OR iv_action = 'SKILL_MANAGE' OR iv_action = 'SKILL_CLOSE'.
      clear_skill_preview( ).
      CLEAR: mv_skill_panel, mv_skill_owner, mv_skill_keyword, mv_skill_state, mv_skill_after.
      mv_skill_scope = 'P'.
      CASE iv_action.
        WHEN 'SKILL_PICK'. mv_skill_panel = 'SELECT'.
        WHEN 'SKILL_MANAGE'. mv_skill_panel = 'ADMIN'.
      ENDCASE.
      RETURN.
    ENDIF.
    CHECK mv_skill_panel IS NOT INITIAL.
    IF iv_action = 'SKILL_FILTER'.
      SPLIT iv_payload AT cl_abap_char_utilities=>newline
        INTO DATA(scope) DATA(state) DATA(owner) DATA(keyword).
      IF ( scope <> 'G' AND scope <> 'P' ) OR strlen( keyword ) > 100 OR strlen( owner ) > 12
        OR ( state IS NOT INITIAL AND state <> 'ENABLED' AND state <> 'DISABLED' ).
        mv_status = '技能筛选条件无效。'. RETURN.
      ENDIF.
      IF scope = 'G' AND zcl_ai_skill_manager=>inherits_deployed_skills( ) = abap_true.
        mv_status = '全局技能库仅对 ABAP 开头的账号开放。'. RETURN.
      ENDIF.
      IF owner IS NOT INITIAL AND ( scope <> 'P' OR mv_skill_panel <> 'ADMIN'
        OR zcl_ai_skill_manager=>can_manage( ) = abap_false ).
        mv_status = '当前账号不能管理其他用户的技能。'. RETURN.
      ENDIF.
      mv_skill_scope = scope.
      mv_skill_keyword = keyword.
      mv_skill_owner = to_upper( owner ).
      mv_skill_state = state.
      CLEAR mv_skill_after.
      clear_skill_preview( ).
      RETURN.
    ENDIF.
    IF iv_action = 'SKILL_FIRST' OR iv_action = 'SKILL_NEXT'.
      IF iv_action = 'SKILL_FIRST'.
        CLEAR mv_skill_after.
      ELSE.
        DATA(next_page) = skill_page( ).
        IF next_page-status = 'OK' AND next_page-more = abap_true AND next_page-next_id = iv_payload.
          mv_skill_after = next_page-next_id.
        ENDIF.
      ENDIF.
      RETURN.
    ENDIF.
    IF mv_skill_panel = 'SELECT'.
      IF iv_action = 'SKILL_APPLY_DEPLOYED' OR iv_action = 'SKILL_MUTE_DEPLOYED'.
        change_deployment_selection( iv_skill_id = iv_payload iv_active = boolc( iv_action = 'SKILL_APPLY_DEPLOYED' ) ). RETURN.
      ENDIF.
      IF iv_action <> 'SKILL_APPLY' AND iv_action <> 'SKILL_CLEAR'. RETURN. ENDIF.
      DATA names TYPE lcl_chat_session=>ty_skill_names.
      IF iv_action = 'SKILL_APPLY'.
        DATA(available) = skill_page( ).
        IF available-status <> 'OK'. mv_status = available-message. RETURN. ENDIF.
        names = ms_live_snapshot-selected_skills.
        IF ms_live_snapshot IS INITIAL. names = ms_saved-selected_skills. ENDIF.
        DATA checked TYPE string_table.
        IF iv_payload IS NOT INITIAL. SPLIT iv_payload AT ',' INTO TABLE checked. ENDIF.
        LOOP AT available-entries INTO DATA(entry).
          IF entry-scope = 'G' AND entry-deploy_mode IS NOT INITIAL. CONTINUE. ENDIF.
          DATA(ref) = |{ entry-scope }:{ entry-skill_id }|.
          DELETE names WHERE table_line = ref.
          IF entry-scope = 'G'. DELETE names WHERE table_line = entry-skill_id. ENDIF.
          IF line_exists( checked[ table_line = ref ] ). APPEND ref TO names. ENDIF.
        ENDLOOP.
        LOOP AT checked INTO DATA(pick).
          IF NOT line_exists( names[ table_line = pick ] ).
            mv_status = '所选技能已变更，请刷新后重选。'. RETURN.
          ENDIF.
        ENDLOOP.
      ENDIF.
      DATA(selector) = NEW lcl_chat_session( ).
      mv_status = selector->set_selected_skills( names ).
      IF mv_status IS NOT INITIAL. RETURN. ENDIF.
      DATA(selected) = selector->get_selected_skills( ).
      mv_status = persist_skill_selection( selected ).
      IF mv_status IS NOT INITIAL. RETURN. ENDIF.
      mv_status = COND #( WHEN selected IS INITIAL THEN '已清空本会话的手选技能。' ELSE '本会话技能已更新。' ).
      RETURN.
    ENDIF.

    IF mv_skill_scope = 'G' AND zcl_ai_skill_manager=>can_manage( ) = abap_false.
      mv_status = '当前账号没有管理全局技能的权限。'. RETURN.
    ENDIF.
    DATA outcome TYPE zcl_ai_skill_manager=>ty_result.
    DATA etag TYPE sysuuid_c32.
    CASE iv_action.
      WHEN 'SKILL_UPLOAD'.
        upload_skill( ). RETURN.
      WHEN 'SKILL_CANCEL'.
        clear_skill_preview( ). RETURN.
      WHEN 'SKILL_REVIEW'.
        IF mv_skill_edit_id IS INITIAL. mv_status = '新增技能请上传 SKILL.md。'. RETURN. ENDIF.
        mv_skill_editor = iv_payload.
        preview_skill( cl_abap_codepage=>convert_to( source = iv_payload codepage = 'UTF-8' ) ).
        RETURN.
      WHEN 'SKILL_EDIT'.
        clear_skill_preview( ).
        outcome = zcl_ai_skill_manager=>load( skill_id = iv_payload scope = mv_skill_scope
          admin = abap_true owner = mv_skill_owner ).
        IF outcome-status = 'OK'.
          mv_skill_editor = outcome-markdown.
          mv_skill_edit_id = outcome-entry-skill_id.
          mv_skill_edit_etag = outcome-entry-etag.
        ENDIF.
        mv_status = outcome-message.
        RETURN.
      WHEN 'SKILL_INSTALL'.
        IF mv_skill_preview_token IS INITIAL OR iv_etag <> mv_skill_preview_token OR mv_skill_content IS INITIAL.
          mv_status = '技能预览已失效，请重新校验后确认。'. RETURN.
        ENDIF.
        outcome = zcl_ai_skill_manager=>replace( filename = 'SKILL.md' content = mv_skill_content
          expected_etag = ms_skill_preview-entry-etag scope = mv_skill_scope owner = mv_skill_owner
          confirm_deployed = boolc( ms_skill_preview-entry-deploy_mode IS NOT INITIAL ) ).
        IF outcome-status = 'OK' OR outcome-status = 'CONFLICT'. clear_skill_preview( ). ENDIF.
      WHEN 'SKILL_PUBLISH_PREVIEW'.
        CHECK mv_skill_scope = 'P'.
        clear_skill_preview( ).
        ms_skill_publish = zcl_ai_skill_manager=>preview_publish( skill_id = iv_payload owner = mv_skill_owner ).
        mv_status = ms_skill_publish-message.
        IF ms_skill_publish-status = 'OK'.
          TRY.
              mv_skill_publish_token = cl_system_uuid=>create_uuid_c32_static( ).
            CATCH cx_uuid_error.
              CLEAR ms_skill_publish.
              mv_status = '无法创建发布预览，请重试。'.
          ENDTRY.
        ENDIF.
        RETURN.
      WHEN 'SKILL_PUBLISH'.
        CHECK mv_skill_scope = 'P' AND mv_skill_publish_token IS NOT INITIAL AND iv_etag = mv_skill_publish_token.
        outcome = zcl_ai_skill_manager=>publish( skill_id = ms_skill_publish-entry-skill_id owner = mv_skill_owner
          expected_source_etag = ms_skill_publish-entry-etag expected_target_etag = ms_skill_publish-target-etag
          confirm_deployed = boolc( ms_skill_publish-target-deploy_mode IS NOT INITIAL ) ).
        clear_skill_preview( ).
      WHEN 'SKILL_ENABLE' OR 'SKILL_DISABLE' OR 'SKILL_DELETE'
        OR 'SKILL_DEPLOY_A' OR 'SKILL_DEPLOY_M' OR 'SKILL_REVOKE'.
        FIND REGEX '^[0-9A-Fa-f]{32}$' IN iv_etag.
        IF sy-subrc <> 0 OR strlen( iv_etag ) <> 32.
          mv_status = '技能确认已失效，请刷新列表后重试。'. RETURN.
        ENDIF.
        etag = iv_etag.
        CASE iv_action.
          WHEN 'SKILL_DELETE'.
            outcome = zcl_ai_skill_manager=>delete( skill_id = iv_payload expected_etag = etag
              scope = mv_skill_scope owner = mv_skill_owner confirm_deployed = abap_true ).
          WHEN 'SKILL_ENABLE' OR 'SKILL_DISABLE'.
            outcome = zcl_ai_skill_manager=>set_enabled( skill_id = iv_payload expected_etag = etag
              enabled = boolc( iv_action = 'SKILL_ENABLE' ) scope = mv_skill_scope
              owner = mv_skill_owner confirm_deployed = abap_true ).
          WHEN OTHERS.
            CHECK mv_skill_scope = 'G'.
            DATA mode TYPE c LENGTH 1.
            mode = COND #( WHEN iv_action = 'SKILL_DEPLOY_A' THEN 'A' WHEN iv_action = 'SKILL_DEPLOY_M' THEN 'M' ).
            outcome = zcl_ai_skill_manager=>deploy( skill_id = iv_payload expected_etag = etag mode = mode ).
        ENDCASE.
      WHEN OTHERS.
        RETURN.
    ENDCASE.
    mv_status = outcome-message.
    IF mv_status IS INITIAL.
      IF outcome-status = 'OK'.
        CASE iv_action.
          WHEN 'SKILL_INSTALL'. mv_status = '技能已保存。'.
          WHEN 'SKILL_ENABLE'. mv_status = '技能已启用。'.
          WHEN 'SKILL_DISABLE'. mv_status = '技能已停用。'.
          WHEN 'SKILL_DELETE'. mv_status = '技能已卸载。'.
          WHEN 'SKILL_PUBLISH'. mv_status = '全局技能已发布。'.
          WHEN 'SKILL_REVOKE'. mv_status = '已撤回全员部署。'.
          WHEN OTHERS. mv_status = '部署已完成。可在「本会话技能」查看；ABAP 开头的账号默认不应用。'.
        ENDCASE.
      ELSE.
        mv_status = '技能操作未完成。'.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD skill_page.
    rs_page = zcl_ai_skill_manager=>search( scope = mv_skill_scope keyword = mv_skill_keyword
      state = mv_skill_state after_id = mv_skill_after owner = mv_skill_owner
      admin = boolc( mv_skill_panel = 'ADMIN' AND ( mv_skill_scope = 'P'
        OR zcl_ai_skill_manager=>can_manage( ) = abap_true ) ) ).
  ENDMETHOD.

  METHOD change_deployment_selection.
    DATA(deployed) = zcl_ai_skill_manager=>list_deployed( ).
    IF deployed-status <> 'OK'. mv_status = deployed-message. RETURN. ENDIF.
    IF NOT line_exists( deployed-entries[ skill_id = iv_skill_id ] ).
      mv_status = '部署状态已变化，请刷新后重试。'. RETURN.
    ENDIF.
    DATA(ref) = |G:{ iv_skill_id }|.
    DATA(names) = ms_saved-selected_skills.
    DATA(muted) = mt_muted_deployments.
    DELETE names WHERE table_line = ref OR table_line = iv_skill_id.
    IF zcl_ai_skill_manager=>inherits_deployed_skills( ) = abap_true.
      DELETE muted WHERE table_line = ref.
      IF iv_active = abap_false. APPEND ref TO muted. ENDIF.
    ELSEIF iv_active = abap_true.
      APPEND ref TO names.
    ENDIF.
    SORT names BY table_line.
    SORT muted BY table_line.
    mv_status = persist_skill_selection( it_names = names it_muted_deployments = muted ).
    IF mv_status IS INITIAL.
      mv_status = COND #( WHEN iv_active = abap_true THEN '本会话将按部署方式使用该技能。' ELSE '已在本会话停用该技能。' ).
    ENDIF.
  ENDMETHOD.

  METHOD persist_skill_selection.
    DATA(muted) = mt_muted_deployments.
    IF it_muted_deployments IS SUPPLIED. muted = it_muted_deployments. ENDIF.
    IF it_names = ms_saved-selected_skills AND muted = mt_muted_deployments.
      ms_live_snapshot-selected_skills = it_names.
      RETURN.
    ENDIF.
    IF ms_entry-conv_id IS NOT INITIAL.
      lcl_chat_store=>set_selected_skills( EXPORTING is_entry = ms_entry it_names = it_names it_muted_deployments = muted
        IMPORTING es_entry = DATA(updated) ev_error = rv_error ).
      IF rv_error IS NOT INITIAL. RETURN. ENDIF.
      ms_entry = updated.
      READ TABLE mt_sessions ASSIGNING FIELD-SYMBOL(<entry>) WITH KEY conv_id = updated-conv_id.
      IF sy-subrc = 0. <entry> = updated. ENDIF.
    ENDIF.
    ms_saved-selected_skills = it_names.
    ms_live_snapshot-selected_skills = it_names.
    mt_muted_deployments = muted.
  ENDMETHOD.

  METHOD upload_skill.
    upload_local_file( EXPORTING iv_title = '选择 SKILL.md（UTF-8，最大 64 KiB）'
      iv_filter = '技能定义 (SKILL.md)|SKILL.md|' iv_max_bytes = zcl_ai_skill_manager=>gc_max_bytes
      IMPORTING ev_content = DATA(content) ev_error = mv_status ).
    IF mv_status IS NOT INITIAL. clear_skill_preview( ). RETURN. ENDIF.
    CHECK content IS NOT INITIAL.
    clear_skill_preview( ).
    preview_skill( content ).
  ENDMETHOD.

  METHOD preview_skill.
    CLEAR: mv_skill_preview_token, mv_skill_content, ms_skill_preview.
    DATA(preview) = zcl_ai_skill_manager=>preview( filename = 'SKILL.md' content = iv_content
      scope = mv_skill_scope owner = mv_skill_owner ).
    IF preview-status <> 'OK'. mv_status = preview-message. RETURN. ENDIF.
    IF mv_skill_edit_id IS NOT INITIAL AND preview-entry-skill_id <> mv_skill_edit_id.
      mv_status = '编辑现有技能时不能修改 ID。新增请上传 SKILL.md。'. RETURN.
    ENDIF.
    IF mv_skill_edit_id IS NOT INITIAL AND preview-entry-etag <> mv_skill_edit_etag.
      mv_status = '技能已被修改，请重新打开后再编辑。'. RETURN.
    ENDIF.
    TRY.
        mv_skill_preview_token = cl_system_uuid=>create_uuid_c32_static( ).
      CATCH cx_uuid_error.
        mv_status = '无法创建技能预览，请重试。'. RETURN.
    ENDTRY.
    mv_skill_content = iv_content.
    ms_skill_preview = preview.
    CLEAR mv_status.
  ENDMETHOD.

  METHOD clear_skill_preview.
    CLEAR: mv_skill_content, ms_skill_preview, mv_skill_preview_token,
      mv_skill_editor, mv_skill_edit_id, mv_skill_edit_etag, ms_skill_publish, mv_skill_publish_token.
  ENDMETHOD.

  METHOD skill_panel.
    rs_panel-mode = mv_skill_panel.
    rs_panel-can_manage = zcl_ai_skill_manager=>can_manage( ).
    rs_panel-inherits = zcl_ai_skill_manager=>inherits_deployed_skills( ).
    rs_panel-selection = ms_live_snapshot-selected_skills.
    IF ms_live_snapshot IS INITIAL. rs_panel-selection = ms_saved-selected_skills. ENDIF.
    rs_panel-muted_deployments = mt_muted_deployments.
    IF rs_panel-inherits = abap_true OR mv_skill_panel = 'SELECT'.
      DATA(deployed) = zcl_ai_skill_manager=>list_deployed( ).
      IF deployed-status <> 'OK' AND mv_skill_panel = 'SELECT'. rs_panel-list_error = deployed-message. ENDIF.
      LOOP AT deployed-entries INTO DATA(deployment).
        APPEND INITIAL LINE TO rs_panel-inherited ASSIGNING FIELD-SYMBOL(<deployed>).
        MOVE-CORRESPONDING deployment TO <deployed>.
      ENDLOOP.
    ENDIF.
    CHECK mv_skill_panel IS NOT INITIAL.
    rs_panel-scope = mv_skill_scope.
    rs_panel-owner = mv_skill_owner.
    rs_panel-keyword = mv_skill_keyword.
    rs_panel-state = mv_skill_state.
    rs_panel-after_id = mv_skill_after.
    rs_panel-editor = mv_skill_editor.
    DATA(catalog) = skill_page( ).
    IF catalog-status = 'OK'.
      LOOP AT catalog-entries INTO DATA(entry).
        APPEND INITIAL LINE TO rs_panel-entries ASSIGNING FIELD-SYMBOL(<skill>).
        MOVE-CORRESPONDING entry TO <skill>.
      ENDLOOP.
      rs_panel-next_id = catalog-next_id.
      IF catalog-more = abap_false. CLEAR rs_panel-next_id. ENDIF.
    ELSE.
      rs_panel-list_error = catalog-message.
    ENDIF.
    CHECK mv_skill_panel = 'ADMIN'.
    IF mv_skill_preview_token IS NOT INITIAL.
      MOVE-CORRESPONDING ms_skill_preview-entry TO rs_panel-preview.
      rs_panel-preview_markdown = ms_skill_preview-markdown.
      rs_panel-preview_token = mv_skill_preview_token.
    ENDIF.
    IF mv_skill_publish_token IS NOT INITIAL.
      MOVE-CORRESPONDING ms_skill_publish-entry TO rs_panel-publish_source.
      MOVE-CORRESPONDING ms_skill_publish-target TO rs_panel-publish_target.
      rs_panel-publish_token = mv_skill_publish_token.
    ENDIF.
  ENDMETHOD.

  METHOD clear_attachment.
    FREE: mt_attachments, mv_image_context.
    CLEAR mv_image_bytes.
  ENDMETHOD.

  METHOD download_file.
    CHECK strlen( iv_file ) = 32 AND iv_file CO '0123456789ABCDEF'.
    lcl_chat_store=>download_file( EXPORTING iv_id = ms_entry-conv_id iv_file = CONV sysuuid_c32( iv_file )
      IMPORTING es_file = DATA(blob) ev_error = DATA(error) ).
    IF error IS NOT INITIAL.
      MESSAGE error TYPE 'S' DISPLAY LIKE 'E'. RETURN.
    ENDIF.
    save_local_file( blob ).
  ENDMETHOD.

  METHOD save_local_file.
    DATA file_name TYPE string.
    DATA path TYPE string.
    DATA full_path TYPE string.
    DATA user_action TYPE i.
    DATA(extension) = to_lower( blob-file-format ).
    DATA(filter) = |文件 (*.{ extension })\|*.{ extension }\|| && cl_gui_frontend_services=>filetype_all.
    CALL METHOD cl_gui_frontend_services=>file_save_dialog
      EXPORTING window_title = '保存 ZAI 文件' default_extension = extension default_file_name = blob-file-filename
                file_filter = filter prompt_on_overwrite = abap_true
      CHANGING filename = file_name path = path fullpath = full_path user_action = user_action
      EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0.
      MESSAGE '无法打开本地保存窗口。' TYPE 'S' DISPLAY LIKE 'E'. RETURN.
    ENDIF.
    CHECK user_action <> cl_gui_frontend_services=>action_cancel AND full_path IS NOT INITIAL.
    DATA binary TYPE solix_tab.
    CALL FUNCTION 'SCMS_XSTRING_TO_BINARY'
      EXPORTING buffer = blob-body TABLES binary_tab = binary.
    DATA(bytes) = xstrlen( blob-body ).
    CALL METHOD cl_gui_frontend_services=>gui_download
      EXPORTING filename = full_path filetype = 'BIN' bin_filesize = bytes
      CHANGING data_tab = binary EXCEPTIONS OTHERS = 1.
    IF sy-subrc = 0. CALL METHOD cl_gui_cfw=>flush EXCEPTIONS OTHERS = 1. ENDIF.
    IF sy-subrc <> 0. MESSAGE '无法保存下载文件。' TYPE 'S' DISPLAY LIKE 'E'. ENDIF.
  ENDMETHOD.

  METHOD apply_chat_mode.
    CHECK iv_revision >= mv_mode_revision.
    mv_mode_revision = iv_revision.
    CHECK mv_deep_mode <> iv_deep OR mv_review_enabled <> iv_review_enabled.
    IF ms_entry-conv_id IS NOT INITIAL.
      rv_error = lcl_chat_store=>set_deep_mode( iv_id = ms_entry-conv_id iv_deep = iv_deep
        iv_review_enabled = iv_review_enabled ).
    ENDIF.
    IF rv_error IS INITIAL.
      mv_deep_mode = iv_deep.
      mv_review_enabled = iv_review_enabled.
    ENDIF.
  ENDMETHOD.

  METHOD send_prompt.
    IF zcl_ai_chat_async_pipe=>has_deep_link( ms_entry-conv_id ) = abap_true.
      restore_deep_link( ).
      refresh( iv_patch = 'RESULT' ).
      RETURN.
    ENDIF.
    DATA(prompt) = iv_prompt.
    IF mv_image_bytes > 0.
      FIND REGEX '[^[:space:]]' IN prompt.
      IF sy-subrc <> 0. prompt = '请概述各附件中能确认的内容，并指出待核实之处。'. ENDIF.
    ENDIF.
    IF iv_deep = abap_true.
      FIND REGEX '^(/深度查证|/续查|/结束查证)([[:space:]]|$)' IN prompt.
      IF sy-subrc <> 0. prompt = |/深度查证 { prompt }|. ENDIF.
    ENDIF.
    IF mt_attachments IS INITIAL AND mv_image_context IS INITIAL.
      DATA(local_prompt) = lcl_chat_session=>local_memory_prompt( prompt ).
      IF local_prompt IS NOT INITIAL. prompt = local_prompt. ENDIF.
    ENDIF.
    DATA(base) = COND lcl_chat_session=>ty_snapshot( WHEN ms_live_snapshot IS INITIAL THEN ms_saved ELSE ms_live_snapshot ).
    DATA selector TYPE REF TO lcl_chat_session.
    DATA skills_json TYPE string.
    DATA(error) = CONV string( '' ).
    TRY.
        selector = NEW lcl_chat_session( ).
        error = selector->set_selected_skills( base-selected_skills ).
        IF error IS INITIAL.
          selector->prepare_frozen_skills( EXPORTING iv_prompt = prompt iv_has_image = boolc( mv_image_bytes > 0 )
            it_muted_deployments = mt_muted_deployments
            IMPORTING et_skills = DATA(skills) ev_error = error ).
        ENDIF.
        IF error IS INITIAL.
          skills_json = zcl_llm_common=>to_json( data = skills compress = abap_false ).
        ENDIF.
      CATCH cx_root.
        error = '无法核实当前所选技能，请稍后重试。'.
    ENDTRY.
    IF error IS NOT INITIAL OR skills_json IS INITIAL.
      mv_status = COND #( WHEN error IS NOT INITIAL THEN error ELSE '无法准备本次提交的技能快照。' ).
      refresh( iv_patch = 'STATUS' ).
      RETURN.
    ENDIF.

    " 接受一次提交。技能正文和图片在启动后台前固定；浏览器里的下一份草稿不会进入这里。
    mv_ticket_used = abap_true.
    CLEAR ms_run_log.
    CLEAR mv_history_page.
    mv_run_prompt = prompt.
    " 重试仍使用这次提交时的复核选择。运行中切换只影响下一题。
    mv_run_review_enabled = iv_review_enabled.
    mv_run_skill_snapshot_json = skills_json.
    mv_run_skill_notice = selector->get_skill_notice( ).
    ms_run_base = base.
    mt_run_base_messages = mt_live_messages.
    mt_run_skills = selector->get_selected_skills( ).
    IF mv_run_prompt CP '/深度查证 *'. error = register_deep( ). ENDIF.
    IF error IS INITIAL. error = launch_run( mv_run_prompt ). ENDIF.
    IF error IS NOT INITIAL.
      close_worker( ).
      mv_retry_available = abap_true.
      mv_status = error.
    ENDIF.
    refresh( iv_patch = 'STATUS' ).
  ENDMETHOD.

  METHOD register_deep.
    DATA(link) = VALUE zcl_ai_chat_async_pipe=>ty_deep_link( state = 'Q' prompt = mv_run_prompt ).
    TRY.
        link-task_id = cl_system_uuid=>create_uuid_c32_static( ).
      CATCH cx_uuid_error.
        rv_error = '无法准备深度查证，请重试。'. RETURN.
    ENDTRY.
    DATA(snapshot) = ms_run_base.
    DATA(prefix) = strlen( `/深度查证 ` ).
    DATA(question) = substring( val = mv_run_prompt off = prefix ).
    DATA(trimmed_question) = condense( question ).
    IF trimmed_question IS INITIAL.
      rv_error = '请输入深度查证的问题。'. RETURN.
    ENDIF.
    APPEND VALUE #( role = 'U' content = question ) TO snapshot-messages.
    CLEAR snapshot-interrupted.
    DATA(entry) = ms_entry.
    IF entry-conv_id IS INITIAL.
      entry-deep_mode = mv_deep_mode.
      entry-review_enabled = mv_review_enabled.
    ENDIF.
    lcl_chat_store=>save( EXPORTING is_snapshot = snapshot is_deep_start = link it_muted_deployments = mt_muted_deployments
      IMPORTING ev_error = rv_error CHANGING cs_entry = entry ).
    CHECK rv_error IS INITIAL.
    close_worker( ).
    ms_entry = entry. ms_saved = snapshot.
    mv_link_task = link-task_id. mv_deep_task_id = link-task_id. mv_progress_id = link-task_id.
    ms_run_log-deep = abap_true.
    update_sessions( ).
  ENDMETHOD.

  METHOD restore_deep_link.
    DATA(link) = zcl_ai_chat_async_pipe=>read_deep_link( ms_entry-conv_id ).
    IF link IS INITIAL.
      IF zcl_ai_chat_async_pipe=>has_deep_link( ms_entry-conv_id ) = abap_true.
        mv_status = '原任务记录暂时无法读取，已保留会话及结果，请稍后重新打开。'. RETURN.
      ENDIF.
      DATA(user_count) = 0.
      LOOP AT ms_saved-messages TRANSPORTING NO FIELDS WHERE role = 'U'. ADD 1 TO user_count. ENDLOOP.
      IF line_exists( mt_run_logs[ question = user_count deep = abap_true ] ). mv_status = '已有深度查证结果。'. ENDIF.
      RETURN.
    ENDIF.
    IF link-revision <> ms_entry-revision.
      lcl_chat_store=>load( EXPORTING iv_id = ms_entry-conv_id
        IMPORTING es_entry = DATA(entry) es_snapshot = DATA(snapshot) ev_error = mv_status et_run_logs = DATA(logs)
          et_muted_deployments = DATA(muted) ).
      IF mv_status IS NOT INITIAL OR entry-revision <> link-revision. RETURN. ENDIF.
      ms_entry = entry. ms_saved = snapshot. mt_run_logs = logs. ms_live_snapshot = snapshot.
      mt_muted_deployments = muted.
    ENDIF.
    CHECK ms_saved-messages IS NOT INITIAL AND ms_saved-messages[ lines( ms_saved-messages ) ]-role = 'U'.
    ms_run_base = ms_saved.
    DELETE ms_run_base-messages INDEX lines( ms_run_base-messages ).
    CLEAR mt_live_messages.
    mv_link_task = link-task_id. mv_deep_task_id = link-task_id. mv_progress_id = link-task_id.
    mv_run_prompt = link-prompt. mt_run_skills = ms_run_base-selected_skills. mv_run_skill_snapshot_json = '[]'.
    mv_link_restored = abap_true. mv_ticket_used = abap_true.
    CLEAR: mv_retry_available, mv_paused.
    ms_run_log = VALUE #( deep = abap_true reconnected = abap_true progress = link-progress ).
    poll_deep_link( iv_refresh = abap_false ).
  ENDMETHOD.

  METHOD poll_deep_link.
    DATA(link) = zcl_ai_chat_async_pipe=>read_deep_link( ms_entry-conv_id ).
    DATA(patch) = CONV string( 'STATUS' ).
    DATA(old_status) = mv_status.
    DATA(changed) = collect_run_progress( ).
    IF link IS INITIAL AND zcl_ai_chat_async_pipe=>has_deep_link( ms_entry-conv_id ) = abap_true.
      mv_busy = abap_false. mv_retry_available = abap_true. mv_link_restored = abap_true.
      mv_status = '暂时无法读取查证状态。重试只会重新查询原任务。'.
    ELSEIF link-task_id <> mv_link_task.
      " 另一个窗口可能已完成归档。当前窗口只重新读取，不再追加问题或结果。
      lcl_chat_store=>load( EXPORTING iv_id = ms_entry-conv_id IMPORTING es_entry = DATA(entry)
        es_snapshot = DATA(snapshot) ev_error = mv_status et_run_logs = DATA(logs) et_muted_deployments = DATA(muted) ).
      IF mv_status IS INITIAL.
        ms_entry = entry. ms_saved = snapshot. ms_live_snapshot = snapshot. mt_run_logs = logs.
        mt_muted_deployments = muted.
        CLEAR: mt_live_messages, mv_save_error.
        mv_status = '已同步原会话的查证状态。'.
      ENDIF.
      mv_busy = abap_false.
      close_worker( ).
      finish_ticket( ).
      patch = 'RESULT'.
    ELSEIF link-state = 'D'.
      apply_deep_link( link ).
      IF mv_link_task IS INITIAL. patch = 'RESULT'. ENDIF.
    ELSEIF zcl_ai_chat_async_pipe=>queued_deep_link( link ) = abap_true.
      mv_status = '仍在查证，等待原后台任务启动……'.
      mv_busy = abap_true.
    ELSEIF zcl_ai_chat_async_pipe=>lock_deep_link( ms_entry-conv_id ) = abap_false.
      mv_busy = abap_true.
      DATA(progress) = ms_run_log-progress.
      mv_status = COND #( WHEN progress-round_number > 0 AND progress-tool_name IS NOT INITIAL
        THEN |仍在查证 · 第 { progress-round_number } 轮 { progress-tool_name }|
        WHEN progress-phase = 'SUMMARY' THEN '仍在查证，正在整理结果……'
        ELSE '仍在查证，等待原后台返回……' ).
    ELSE.
      link = zcl_ai_chat_async_pipe=>read_deep_link( ms_entry-conv_id ).
      zcl_ai_chat_async_pipe=>unlock_deep_link( ms_entry-conv_id ).
      IF link-task_id <> mv_link_task OR link-state = 'D'.
        " 工作进程刚释放锁，下一次读取会看到已提交的结果或新版本。
        mv_busy = abap_true.
      ELSEIF zcl_ai_chat_async_pipe=>load_checkpoint( link-task_id ) IS NOT INITIAL.
        DATA(auto_reconnect) = CONV abap_bool( boolc( mv_link_restored = abap_false
          AND ( mv_worker_interrupted = abap_true OR link-reply-deep_recoverable = abap_true )
          AND mv_deep_reconnects < gc_deep_reconnect_limit ) ).
        mv_busy = abap_false.
        close_worker( ).
        mv_paused = abap_true.
        mv_status = '可从检查点继续，已完成的查证记录会沿用。'.
        IF auto_reconnect = abap_true.
          ADD 1 TO mv_deep_reconnects.
          DATA(reconnect_error) = launch_run( iv_prompt = mv_run_prompt iv_recover = abap_true ).
          IF reconnect_error IS INITIAL. mv_status = '连接中断，正在接回原查证任务……'. ENDIF.
        ENDIF.
      ELSE.
        " 空读可能来自锁竞争、旧格式或暂时不可见。保留关联，只允许重查状态。
        mv_busy = abap_false.
        close_worker( ).
        mv_retry_available = abap_true.
        mv_link_restored = abap_true.
        mv_status = '暂未读到可用检查点。重试只查原任务状态，放弃重试前会再核对任务。'.
        patch = 'RESULT'.
      ENDIF.
    ENDIF.
    IF iv_refresh = abap_true AND ( patch = 'RESULT' OR changed = abap_true OR mv_status <> old_status ).
      refresh( iv_patch = patch ).
    ENDIF.
  ENDMETHOD.

  METHOD apply_deep_link.
    IF zcl_ai_chat_async_pipe=>lock_deep_link( ms_entry-conv_id ) = abap_false.
      mv_status = '已有结果，正在取回会话……'.
      mv_busy = abap_true.
      RETURN.
    ENDIF.
    zcl_ai_chat_async_pipe=>unlock_deep_link( ms_entry-conv_id ).
    DATA snapshot TYPE lcl_chat_session=>ty_snapshot.
    TRY.
        zcl_llm_common=>from_json( EXPORTING json = link-reply-snapshot_json CHANGING data = snapshot ).
      CATCH cx_root.
        mv_status = '已有结果，但当前无法读取回执。'.
        RETURN.
    ENDTRY.
    IF snapshot-messages IS INITIAL.
      mv_status = '已有回执，但缺少可归档的正文。'. RETURN.
    ENDIF.
    IF link-progress-updated_at >= ms_run_log-progress-updated_at. ms_run_log-progress = link-progress. ENDIF.
    DATA(entry) = ms_entry.
    ms_live_snapshot = snapshot.
    archive_run_log( ).
    lcl_chat_store=>save( EXPORTING is_snapshot = snapshot it_run_logs = mt_run_logs iv_deep_result = link-task_id
      IMPORTING ev_error = mv_save_error CHANGING cs_entry = entry ).
    IF mv_save_error IS NOT INITIAL. mv_status = '已有结果，正在取回会话……'. RETURN. ENDIF.
    ms_entry = entry. ms_saved = snapshot.
    CLEAR mt_live_messages.
    IF mv_request_ready = abap_true AND mv_worker_response IS NOT INITIAL.
      TRY.
          DATA(reply) = zcl_ai_chat_async_pipe=>decode_result( mv_worker_response ).
          IF reply-request_id = mv_request_id AND reply-snapshot_json = link-reply-snapshot_json.
            mt_live_messages = zcl_ai_chat_async_pipe=>display_messages( reply-messages ).
            mv_registered_tools = reply-registered_tools.
          ENDIF.
        CATCH cx_root.
          CLEAR mt_live_messages.
      ENDTRY.
    ENDIF.
    CLEAR mv_busy.
    close_worker( ).
    clear_attachment( ).
    finish_ticket( ).
    update_sessions( ).
    mv_status = '已有结果，已保存到原会话。'.
  ENDMETHOD.

  METHOD run_action.
    CASE iv_action.
      WHEN 'RUN_POLL'.
        poll_run( ).
        RETURN.
      WHEN 'RUN_RETRY'.
        CHECK mv_busy = abap_false AND mv_retry_available = abap_true.
        IF mv_link_task IS NOT INITIAL AND mv_link_restored = abap_true.
          CLEAR mv_retry_available.
          poll_deep_link( iv_refresh = abap_false ).
          refresh( iv_patch = 'RESULT' ).
          RETURN.
        ENDIF.
        DATA retry_error TYPE string.
        IF mv_run_prompt CP '/深度查证 *' AND mv_link_task IS INITIAL. retry_error = register_deep( ). ENDIF.
        IF retry_error IS INITIAL. retry_error = launch_run( mv_run_prompt ). ENDIF.
        IF retry_error IS NOT INITIAL. mv_status = retry_error. ENDIF.
      WHEN 'RUN_CONTINUE' OR 'RUN_FINISH'.
        CHECK mv_busy = abap_false.
        IF mv_link_task IS NOT INITIAL AND mv_paused = abap_true.
          close_worker( ).
          DATA(link_error) = launch_run( iv_prompt = mv_run_prompt iv_recover = abap_true
            iv_finish_checkpoint = boolc( iv_action = 'RUN_FINISH' ) ).
          IF link_error IS NOT INITIAL. mv_status = link_error. ENDIF.
        ELSEIF mv_paused = abap_true.
          IF mv_worker_task IS INITIAL OR mv_paused_request_id IS INITIAL.
            finish_failed_resume( ).
            RETURN.
          ENDIF.
          DATA(command) = COND string( WHEN iv_action = 'RUN_CONTINUE' THEN '解除本题 Token 上限并继续'
                                       ELSE '按已有证据作答' ).
          DATA(resume_error) = launch_run( iv_prompt = command
                                           iv_new_turn = abap_false ).
          IF resume_error IS NOT INITIAL. mv_status = resume_error. ENDIF.
        ELSEIF iv_action = 'RUN_FINISH' AND mv_retry_available = abap_true.
          IF mv_link_task IS NOT INITIAL.
            mv_status = lcl_chat_store=>discard_deep( is_entry = ms_entry iv_task = mv_link_task ).
            IF mv_status IS NOT INITIAL. refresh( iv_patch = 'STATUS' ). RETURN. ENDIF.
            CLEAR mv_link_task.
          ENDIF.
          mt_live_messages = mt_run_base_messages.
          ms_live_snapshot = ms_run_base.
          clear_attachment( ).
          mv_status = '已结束失败的请求。'.
          finish_ticket( ).
          refresh( iv_patch = 'RESULT' ).
          RETURN.
        ELSE.
          RETURN.
        ENDIF.
    ENDCASE.
    refresh( iv_patch = 'STATUS' ).
  ENDMETHOD.

  METHOD launch_run.
    DATA(task) = mv_worker_task.
    DATA action TYPE char10.
    DATA request_id TYPE sysuuid_c32.
    DATA payload TYPE xstring.
    DATA image TYPE xstring.
    DATA request TYPE zcl_ai_chat_async_pipe=>ty_request.
    TRY.
        request-prompt = iv_prompt.
        action = 'TURN'.
        IF iv_recover = abap_true.
          action = 'RECOVER'.
          request-resume_of_request = mv_deep_task_id.
        ELSEIF iv_new_turn = abap_false.
          action = 'RESUME'.
          request-resume_of_request = mv_paused_request_id.
        ELSE.
          " 只有 TURN 提供本题开关，续跑和接回由后台读取原请求。
          request-review_enabled = mv_run_review_enabled.
        ENDIF.
        IF mv_link_task IS NOT INITIAL.
          request-conversation_id = ms_entry-conv_id.
          request-finish_from_checkpoint = iv_finish_checkpoint.
        ENDIF.
        IF task IS INITIAL.
          IF iv_new_turn = abap_false.
            rv_error = '已暂停的后台会话不可用，请重新提交问题。'. RETURN.
          ENDIF.
          task = cl_system_uuid=>create_uuid_c32_static( ).
          request-snapshot_json = zcl_llm_common=>to_json( data = ms_run_base compress = abap_false ).
        ENDIF.
        IF iv_new_turn = abap_true.
          request-selected_skills = mt_run_skills.
          request-skill_snapshot_json = mv_run_skill_snapshot_json.
          IF iv_recover = abap_false.
            request-image_context = mv_image_context.
            IF request-image_context IS INITIAL AND mt_attachments IS NOT INITIAL.
              request-image_mime = lcl_chat_vision=>gc_batch_mime.
              EXPORT files = mt_attachments TO DATA BUFFER image COMPRESSION OFF.
              IF xstrlen( image ) > lcl_chat_vision=>gc_max_packet_bytes.
                rv_error = '附件数据超过后台传输上限。'. RETURN.
              ENDIF.
            ENDIF.
          ENDIF.
        ENDIF.
        request_id = cl_system_uuid=>create_uuid_c32_static( ).
        IF mv_link_task IS NOT INITIAL AND action = 'TURN'. request_id = mv_link_task. ENDIF.
        payload = zcl_ai_chat_async_pipe=>encode_request( request ).
        IF iv_new_turn = abap_true AND zcl_ai_chat_async_pipe=>seal_skill_snapshot(
              request_id = request_id skill_snapshot_json = request-skill_snapshot_json snapshot_json = request-snapshot_json
              binding = zcl_ai_chat_async_pipe=>deep_binding( request ) ) <> abap_true.
          rv_error = '无法校验本次提交的技能及历史快照，请重试。'. RETURN.
        ENDIF.
      CATCH cx_root.
        rv_error = '无法准备后台请求，请重试。'.
        RETURN.
    ENDTRY.

    CALL FUNCTION 'Z_AI_CHAT_WORKER' STARTING NEW TASK task DESTINATION 'NONE' CALLING receive_run ON END OF TASK
      EXPORTING iv_action = action iv_request_id = request_id iv_payload = payload iv_image = image
      EXCEPTIONS system_failure = 1 communication_failure = 2 resource_failure = 3 OTHERS = 4.
    IF sy-subrc <> 0.
      zcl_ai_chat_async_pipe=>clear_skill_snapshot( request_id ).
      rv_error = '暂时无法启动后台查证，请重试。'.
      RETURN.
    ENDIF.
    mv_worker_task = task.
    mv_request_id = request_id.
    IF action = 'TURN'.
      IF iv_prompt CP '/深度查证 *'.
        mv_deep_task_id = request_id.
      ELSE.
        DATA(command) = condense( iv_prompt ).
        FIND REGEX '^/续查 ([0-9A-Fa-f]{32})$' IN command SUBMATCHES DATA(recovered_id).
        IF sy-subrc = 0 AND image IS INITIAL AND request-image_context IS INITIAL.
          mv_deep_task_id = to_upper( recovered_id ).
        ENDIF.
      ENDIF.
      IF mv_deep_task_id IS INITIAL.
        zcl_ai_chat_async_pipe=>clear_progress( mv_progress_id ).
        mv_progress_id = request_id.
      ELSE.
        mv_progress_id = mv_deep_task_id.
        ms_run_log-deep = abap_true.
      ENDIF.
    ENDIF.
    CLEAR: mv_request_ready, mv_worker_response, mv_worker_error, mv_worker_interrupted, mv_paused, mv_retry_available.
    mv_busy = abap_true.
    mv_status = COND #( WHEN image IS NOT INITIAL THEN '正在读取附件……' ELSE '模型正在处理……' ).
  ENDMETHOD.

  METHOD receive_run.
    " 连接继续保留模型状态。已关闭会话的迟到回调只回收结果，不再更新界面或档案。
    IF p_task = mv_worker_task AND mv_request_id IS NOT INITIAL AND mv_busy = abap_true.
      RECEIVE RESULTS FROM FUNCTION 'Z_AI_CHAT_WORKER' KEEPING TASK
        IMPORTING ev_result = mv_worker_response ev_error = mv_worker_error
        EXCEPTIONS system_failure = 1 communication_failure = 2 OTHERS = 3.
      IF sy-subrc <> 0.
        mv_worker_interrupted = boolc( sy-subrc = 1 OR sy-subrc = 2 ).
        CLEAR mv_worker_response.
        mv_worker_error = '未能接收后台查证结果，请重试。'.
      ENDIF.
      mv_request_ready = abap_true.
    ELSE.
      RECEIVE RESULTS FROM FUNCTION 'Z_AI_CHAT_WORKER'
        EXCEPTIONS system_failure = 1 communication_failure = 2 OTHERS = 3.
    ENDIF.
  ENDMETHOD.

  METHOD poll_run.
    IF mv_link_task IS NOT INITIAL.
      IF mv_request_id IS NOT INITIAL AND mv_request_ready = abap_false.
        WAIT UNTIL mv_request_ready = abap_true UP TO gc_dispatch_wait SECONDS.
      ENDIF.
      poll_deep_link( ).
      RETURN.
    ENDIF.
    IF mv_reconnect_pending = abap_true.
      CLEAR mv_reconnect_pending.
      DATA(recovery_error) = launch_deep_recovery( ).
      IF recovery_error IS NOT INITIAL. finish_deep_failure( recovery_error ). ENDIF.
      RETURN.
    ENDIF.
    CHECK mv_busy = abap_true AND mv_request_id IS NOT INITIAL.
    IF mv_request_ready = abap_false.
      " 短暂交还工作进程以接收已完成的 aRFC，轮询不会等待模型完成。
      WAIT UNTIL mv_request_ready = abap_true UP TO gc_dispatch_wait SECONDS.
    ENDIF.
    IF mv_request_ready = abap_true.
      apply_run_result( ).
      RETURN.
    ENDIF.

    IF collect_run_progress( ) = abap_false. RETURN. ENDIF.
    DATA(progress) = ms_run_log-progress.
    CASE progress-phase.
      WHEN 'PREPARE'. mv_status = '正在准备问题……'.
      WHEN 'IMAGE'. mv_status = '正在读取附件……'.
      WHEN 'MODEL'. mv_status = '正在等待模型回复……'.
      WHEN 'TOOLS'.
        mv_status = COND #( WHEN progress-tool_name IS INITIAL THEN '正在处理 SAP 工具请求……'
          WHEN ms_run_log-deep = abap_true THEN |第 { progress-round_number } 轮，正在执行 { progress-tool_name }……|
          ELSE '正在执行 SAP 只读工具……' ).
      WHEN 'SUMMARY'. mv_status = '正在整理查证结果……'.
    ENDCASE.
    refresh( iv_patch = 'STATUS' ).
  ENDMETHOD.

  METHOD collect_run_progress.
    DATA(progress) = zcl_ai_chat_async_pipe=>read_progress( mv_progress_id ).
    CHECK progress-updated_at > ms_run_log-progress-updated_at.
    " 恢复任务沿用原编号。即使共享缓冲被淘汰，当前界面已收到的轮次也会保留。
    LOOP AT ms_run_log-progress-tools INTO DATA(tool).
      IF lines( progress-tools ) >= 100. EXIT. ENDIF.
      INSERT tool INTO TABLE progress-tools.
    ENDLOOP.
    progress-image_started = boolc( progress-image_started = abap_true OR ms_run_log-progress-image_started = abap_true ).
    progress-model_started = boolc( progress-model_started = abap_true OR ms_run_log-progress-model_started = abap_true ).
    progress-summary_started = boolc( progress-summary_started = abap_true OR ms_run_log-progress-summary_started = abap_true ).
    ms_run_log-progress = progress.
    changed = abap_true.
  ENDMETHOD.

  METHOD archive_run_log.
    DATA(question) = 0.
    DATA(previous) = 0.
    LOOP AT ms_live_snapshot-messages TRANSPORTING NO FIELDS WHERE role = 'U'. ADD 1 TO question. ENDLOOP.
    LOOP AT ms_run_base-messages TRANSPORTING NO FIELDS WHERE role = 'U'. ADD 1 TO previous. ENDLOOP.
    CHECK question > previous.
    ms_run_log-question = question.
    MODIFY TABLE mt_run_logs FROM ms_run_log.
    IF sy-subrc <> 0. INSERT ms_run_log INTO TABLE mt_run_logs. ENDIF.
  ENDMETHOD.

  METHOD launch_deep_recovery.
    ms_run_log-reconnected = abap_true.
    ADD 1 TO mv_deep_reconnects.
    rv_error = launch_run( iv_prompt = mv_run_prompt iv_recover = abap_true ).
    IF rv_error IS NOT INITIAL AND mv_deep_reconnects < gc_deep_reconnect_limit.
      " 首次连接尚未建立，由当前页面的下一次轮询重试。
      mv_busy = abap_true.
      mv_reconnect_pending = abap_true.
      CLEAR rv_error.
    ENDIF.
    IF rv_error IS INITIAL.
      mv_status = '连接中断，正在接回原查证任务……'.
      refresh( iv_patch = 'STATUS' ).
    ENDIF.
  ENDMETHOD.

  METHOD finish_deep_failure.
    CLEAR mv_busy.
    close_worker( ).
    mv_status = |{ iv_error } 未能接回原任务。可稍后用 /续查 { mv_deep_task_id } 查看。|.
    IF mv_run_skill_notice IS NOT INITIAL. mv_status = mv_status && ` ` && mv_run_skill_notice. ENDIF.
    clear_attachment( ).
    save_transcript( ).
    finish_ticket( ).
    refresh( iv_patch = 'RESULT' ).
  ENDMETHOD.

  METHOD apply_run_result.
    collect_run_progress( ).
    DATA(reply) = VALUE zcl_ai_chat_async_pipe=>ty_result( ).
    DATA snapshot TYPE lcl_chat_session=>ty_snapshot.
    DATA messages TYPE zllm_msgs.
    DATA(error) = mv_worker_error.
    DATA(interrupted) = mv_worker_interrupted.
    DATA(request_id) = mv_request_id.
    DATA(frozen_notice) = mv_run_skill_notice.
    DATA(was_resume) = boolc( mv_paused_request_id IS NOT INITIAL ).
    IF error IS INITIAL.
      TRY.
          reply = zcl_ai_chat_async_pipe=>decode_result( mv_worker_response ).
          IF reply-request_id = request_id AND reply-snapshot_json IS NOT INITIAL.
            zcl_llm_common=>from_json( EXPORTING json = reply-snapshot_json CHANGING data = snapshot ).
            messages = zcl_ai_chat_async_pipe=>display_messages( reply-messages ).
          ELSEIF reply-request_id = request_id AND reply-error IS NOT INITIAL.
            error = reply-error.
          ELSE.
            error = '后台结果与当前请求不匹配，请重试。'.
          ENDIF.
        CATCH cx_root.
          error = '无法读取后台查证结果，请重试。'.
      ENDTRY.
    ENDIF.
    CLEAR: mv_busy, mv_request_id, mv_worker_response, mv_worker_error, mv_worker_interrupted, mv_request_ready.
    zcl_ai_chat_async_pipe=>clear_skill_snapshot( request_id ).
    IF mv_open = abap_true AND mv_deep_task_id IS NOT INITIAL AND
      ( interrupted = abap_true OR ( error IS INITIAL AND reply-deep_recoverable = abap_true ) ).
      IF reply-deep_recoverable = abap_true AND error IS INITIAL.
        ms_live_snapshot = snapshot.
        mt_live_messages = messages.
        mv_registered_tools = reply-registered_tools.
      ENDIF.
      IF mv_deep_reconnects < gc_deep_reconnect_limit.
        IF interrupted = abap_true.
          CLEAR mv_worker_task.
        ELSE.
          close_worker( ).
        ENDIF.
        error = launch_deep_recovery( ).
        IF error IS INITIAL. RETURN. ENDIF.
      ENDIF.
    ENDIF.
    IF was_resume = abap_true
      AND ( error IS NOT INITIAL OR reply-error IS NOT INITIAL ).
      DATA(resume_error) = COND string( WHEN error IS INITIAL
        THEN reply-error ELSE error ).
      finish_failed_resume( resume_error ).
      RETURN.
    ENDIF.
    IF mv_deep_task_id IS NOT INITIAL AND ( error IS NOT INITIAL OR reply-error IS NOT INITIAL ).
      DATA(deep_error) = COND string( WHEN error IS NOT INITIAL THEN error ELSE reply-error ).
      finish_deep_failure( deep_error ).
      RETURN.
    ENDIF.
    IF error IS NOT INITIAL.
      close_worker( ).
      mt_live_messages = mt_run_base_messages.
      ms_live_snapshot = ms_run_base.
      mv_retry_available = abap_true.
      mv_status = error.
      IF frozen_notice IS NOT INITIAL. mv_status = mv_status && ` ` && frozen_notice. ENDIF.
      refresh( iv_patch = 'RESULT' ).
      RETURN.
    ENDIF.

    IF reply-image_consumed = abap_true.
      " 模型重试沿用已取得的附件回执，释放原始文件。
      mv_image_context = reply-image_context.
      LOOP AT mt_attachments ASSIGNING FIELD-SYMBOL(<file>).
        FREE <file>-bytes.
      ENDLOOP.
    ENDIF.
    mv_status = reply-error.
    mv_paused = reply-paused.
    CLEAR mv_paused_request_id.
    IF mv_paused = abap_true. mv_paused_request_id = request_id. ENDIF.
    IF mv_paused = abap_true AND mv_status IS INITIAL.
      mv_status = '本题已暂停，可以继续查证或基于已有证据作答。'.
    ENDIF.
    IF reply-error IS INITIAL OR mv_paused = abap_true.
      ms_live_snapshot = snapshot.
      mt_live_messages = messages.
      mv_registered_tools = reply-registered_tools.
    ENDIF.
    IF mv_paused = abap_false.
      IF reply-error IS INITIAL.
        clear_attachment( ).
        " 记忆操作不占会话名额或问题序号，不触碰此前的存档和执行记录。
        IF messages IS NOT INITIAL AND messages[ lines( messages ) ]-name = 'ZAI_MEMORY'.
          ms_live_snapshot = ms_run_base.
        ELSE.
          archive_run_log( ).
          save_transcript( ).
        ENDIF.
        finish_ticket( ).
      ELSE.
        " 失败的会话可能保留部分本题回执。重试从接受本题前的快照开始，避免追加重复问题。
        close_worker( ).
        mt_live_messages = mt_run_base_messages.
        ms_live_snapshot = ms_run_base.
        DATA(selection_error) = persist_skill_selection( snapshot-selected_skills ).
        IF selection_error IS INITIAL.
          ms_run_base-selected_skills = snapshot-selected_skills.
        ELSE.
          mv_status = mv_status && ` ` && selection_error.
        ENDIF.
        mv_retry_available = abap_true.
      ENDIF.
    ENDIF.
    IF reply-skill_notice IS NOT INITIAL.
      IF mv_status IS NOT INITIAL. mv_status = mv_status && ` `. ENDIF.
      mv_status = mv_status && reply-skill_notice.
    ENDIF.
    IF frozen_notice IS NOT INITIAL.
      IF mv_status IS NOT INITIAL. mv_status = mv_status && ` `. ENDIF.
      mv_status = mv_status && frozen_notice.
    ENDIF.
    refresh( iv_patch = 'RESULT' ).
  ENDMETHOD.

  METHOD finish_failed_resume.
    " 保留上次接受的暂停结果；后台状态丢失时由用户决定是否重提。
    close_worker( ).
    clear_attachment( ).
    mv_status = '无法继续上次查证，已有结果仍可查看。如需重查，请重新提交问题。'.
    IF iv_error IS NOT INITIAL. mv_status = iv_error && ` ` && mv_status. ENDIF.
    finish_ticket( ).
    refresh( iv_patch = 'RESULT' ).
  ENDMETHOD.

  METHOD close_worker.
    DATA(task) = mv_worker_task.
    DATA(was_busy) = mv_busy.
    CLEAR: mv_worker_task, mv_request_id, mv_request_ready, mv_worker_response, mv_worker_error, mv_worker_interrupted.
    " 正在运行的任务只在回调中释放。同一个任务句柄不可并行再发关闭请求。
    CHECK task IS NOT INITIAL AND was_busy = abap_false.
    DATA action TYPE char10 VALUE 'CLOSE'.
    DATA request_id TYPE sysuuid_c32.
    DATA empty_payload TYPE xstring.
    TRY.
        request_id = cl_system_uuid=>create_uuid_c32_static( ).
      CATCH cx_uuid_error.
        RETURN.
    ENDTRY.
    CALL FUNCTION 'Z_AI_CHAT_WORKER' STARTING NEW TASK task DESTINATION 'NONE' CALLING receive_run ON END OF TASK
      EXPORTING iv_action = action iv_request_id = request_id iv_payload = empty_payload
      EXCEPTIONS system_failure = 1 communication_failure = 2 resource_failure = 3 OTHERS = 4.
  ENDMETHOD.

  METHOD finish_ticket.
    zcl_ai_chat_async_pipe=>clear_progress( mv_progress_id ).
    CLEAR: mv_ticket_used, mv_paused, mv_paused_request_id,
      mv_retry_available, mv_run_prompt, mv_run_review_enabled, mt_run_skills, mv_run_skill_snapshot_json,
      mv_deep_task_id, mv_deep_reconnects, mv_reconnect_pending, mv_link_task, mv_link_restored,
      mv_progress_id, ms_run_log,
      mv_run_skill_notice, ms_run_base, mt_run_base_messages.
    TRY.
        mv_send_ticket = cl_system_uuid=>create_uuid_c32_static( ).
      CATCH cx_uuid_error.
        CLEAR mv_send_ticket.
        mv_status = '无法准备下一次提交，请重新打开会话。'.
    ENDTRY.
  ENDMETHOD.

  METHOD reuse_action.
    CLEAR mv_status.
    CASE action.
      WHEN 'REUSE_OPEN'.
        CLEAR: mv_skill_panel, mv_reuse_detail, mv_reuse_dialog, mv_reuse_focus, ms_reuse_draft.
        mv_reuse_open = abap_true.
      WHEN 'REUSE_FROM_CHAT' OR 'REUSE_DIALOG_RETRY'.
        IF action = 'REUSE_DIALOG_RETRY'.
          CHECK mv_reuse_open = abap_true AND mv_reuse_dialog = abap_true AND strlen( payload ) BETWEEN 1 AND 600.
          IF mv_reuse_focus IS INITIAL.
            mv_reuse_focus = payload.
          ELSE.
            DATA(retry_focus) = |{ mv_reuse_focus }；补充：{ payload }|.
            mv_reuse_focus = COND #( WHEN strlen( retry_focus ) <= 600 THEN retry_focus ELSE payload ).
          ENDIF.
        ELSE.
          CHECK strlen( payload ) <= 600.
          mv_reuse_focus = payload.
        ENDIF.
        CLEAR: mv_skill_panel, mv_reuse_detail, ms_reuse_draft.
        mv_reuse_open = abap_true.
        mv_reuse_dialog = abap_true.
        DATA(dialog) = mt_live_messages.
        IF dialog IS INITIAL. dialog = lcl_chat_session=>transcript_messages( ms_saved ). ENDIF.
        DATA(reused) = zcl_ai_reuse_requests=>prepare_from_dialog(
          source = ms_entry-conv_id messages = dialog logs = mt_run_logs focus = mv_reuse_focus ).
        CASE reused-status.
          WHEN 'OK'. ms_reuse_draft = reused-draft.
          WHEN 'CLARIFY'. mv_status = reused-clarification.
          WHEN 'NO_DIALOG'. mv_status = '请先在当前会话完成一段业务问答，再从对话生成技能。'.
          WHEN OTHERS. mv_status = '暂时未能从对话生成有效草稿，可以补充用途后重试。'.
        ENDCASE.
      WHEN 'REUSE_CLOSE'.
        CLEAR: mv_reuse_open, mv_reuse_detail.
      WHEN 'REUSE_DOWNLOAD'.
        CHECK mv_reuse_open = abap_true AND mv_reuse_dialog = abap_true AND ms_reuse_draft-id IS NOT INITIAL
          AND token = ms_reuse_draft-id AND ms_reuse_draft-source = ms_entry-conv_id.
        DATA(skill_file) = zcl_ai_reuse_requests=>skill_file( ms_reuse_draft ).
        IF skill_file-body IS INITIAL.
          MESSAGE '暂时无法下载技能草稿。' TYPE 'S' DISPLAY LIKE 'E'.
        ELSE.
          save_local_file( skill_file ).
        ENDIF.
        RETURN.
      WHEN 'REUSE_DETAILS'.
        CHECK mv_reuse_open = abap_true AND strlen( payload ) = 32 AND payload CO '0123456789ABCDEF'.
        DATA(request) = zcl_ai_reuse_requests=>load( CONV sysuuid_c32( payload ) ).
        IF request-request_id IS INITIAL.
          mv_status = '无法查看这条需求。'.
        ELSE.
          mv_reuse_detail = request-request_id.
        ENDIF.
      WHEN 'REUSE_BACK'.
        CLEAR mv_reuse_detail.
      WHEN 'REUSE_ZIP'.
        CHECK mv_reuse_open = abap_true AND strlen( payload ) = 32 AND payload CO '0123456789ABCDEF'.
        DATA(pack) = zcl_ai_reuse_requests=>zip( CONV sysuuid_c32( payload ) ).
        IF pack-body IS INITIAL.
          MESSAGE '暂时无法下载这个需求的资料包。' TYPE 'S' DISPLAY LIKE 'E'.
        ELSE.
          save_local_file( pack ).
        ENDIF.
        RETURN.
      WHEN 'REUSE_REVIEW'.
        CHECK mv_reuse_open = abap_true AND strlen( payload ) <= 1000.
        DATA: BEGIN OF review,
                id TYPE string, name TYPE string, action TYPE string, tester TYPE string, evidence TYPE string,
              END OF review.
        TRY.
            zcl_llm_common=>from_json( EXPORTING json = payload CHANGING data = review ).
            CHECK strlen( review-id ) = 32 AND strlen( review-tester ) <= 12.
            DATA(review_status) = zcl_ai_reuse_requests=>review( id = CONV sysuuid_c32( review-id ) name = review-name
              action = review-action etag = CONV sysuuid_c32( token ) tester = CONV syuname( to_upper( review-tester ) )
              evidence = review-evidence ).
            IF review_status = 'OK'.
              mv_status = '审批结果已保存，微信通知已进入待发队列。'.
            ELSE.
              mv_status = |未能保存审批。请核对权限、版本和当前状态（{ review_status }）。|.
            ENDIF.
          CATCH cx_root.
            mv_status = '审批参数无效。'.
        ENDTRY.
      WHEN 'REUSE_SUBMIT'.
        CHECK mv_reuse_open = abap_true AND mv_reuse_dialog = abap_true
          AND ms_reuse_draft-id IS NOT INITIAL AND token = ms_reuse_draft-id
          AND ms_reuse_draft-source = ms_entry-conv_id AND ms_reuse_draft-require_tool = abap_true.
        DATA(status) = zcl_ai_reuse_requests=>submit( ms_reuse_draft ).
        IF status = 'OK'.
          mv_reuse_detail = ms_reuse_draft-id.
          CLEAR: mv_reuse_dialog, mv_reuse_focus.
          mv_status = |需求 { ms_reuse_draft-id } 已提交，微信资料包已进入待发队列。|.
          CLEAR ms_reuse_draft.
        ELSEIF status = 'PACKAGE_UNAVAILABLE'.
          mv_status = 'AstrBot 暂未接收资料包，草稿已保留，可以再次确认提交。'.
        ELSE.
          mv_status = '需求未提交成功，请重试。'.
        ENDIF.
    ENDCASE.
    refresh( draft ).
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
        IF iv_patch IS INITIAL.
          DATA(view_token) = cl_system_uuid=>create_uuid_c32_static( ).
          DATA(send_ticket) = cl_system_uuid=>create_uuid_c32_static( ).
          mv_view_token = view_token.
          mv_send_ticket = send_ticket.
          CLEAR: mv_ticket_used, mv_mode_revision.
          IF mv_link_task IS NOT INITIAL. mv_ticket_used = abap_true. ENDIF.
          mv_entry_new_pending = iv_entry_new.
        ENDIF.
        ls_history = is_draft.
        ls_history-view_token = mv_view_token.
        ls_history-send_ticket = mv_send_ticket.
        ls_history-busy = mv_busy.
        ls_history-paused = mv_paused.
        ls_history-retry_available = mv_retry_available.
        ls_history-font_scale = mv_font_scale.
        ls_history-deep_mode = mv_deep_mode.
        ls_history-review_enabled = mv_review_enabled.
        ls_history-run_logs = mt_run_logs.
        IF mv_ticket_used = abap_true.
          ls_history-show_live_run = abap_true.
          ls_history-live_run = ms_run_log.
        ENDIF.
        ls_history-page = mv_history_page.
        LOOP AT mt_attachments INTO DATA(attachment).
          APPEND VALUE #( name = attachment-name size = attachment-size ) TO ls_history-attachments.
        ENDLOOP.
        ls_history-image_recognized = boolc( mv_image_context IS NOT INITIAL ).
        ls_history-session_id = ms_entry-conv_id.
        ls_history-session_list_ok = mv_session_list_ok.
        ls_history-save_failed = boolc( mv_save_error IS NOT INITIAL ).
        IF iv_patch IS INITIAL OR iv_patch = 'RESULT'.
          IF mt_live_messages IS INITIAL.
            lt_messages = lcl_chat_session=>transcript_messages( ms_saved ).
          ELSE.
            lt_messages = mt_live_messages.
          ENDIF.
          lv_tools = mv_registered_tools.
          IF mv_history_page > 0.
            DATA(ls_range) = lcl_chat_view=>history_range( it_messages = lt_messages iv_page = mv_history_page ).
            mv_history_page = ls_range-page.
            ls_history-page = mv_history_page.
          ENDIF.
          LOOP AT mt_sessions INTO DATA(entry).
            APPEND INITIAL LINE TO ls_history-sessions ASSIGNING FIELD-SYMBOL(<session>).
            MOVE-CORRESPONDING entry TO <session>.
          ENDLOOP.
          ls_history-skills = skill_panel( ).
          ls_history-reuse_open = mv_reuse_open.
          IF mv_reuse_open = abap_true.
            ls_history-reuse_dialog = mv_reuse_dialog.
            IF mv_reuse_dialog = abap_true. ls_history-reuse_feedback = mv_status. ENDIF.
            ls_history-reuse_draft = ms_reuse_draft.
            IF mv_reuse_dialog = abap_false.
              ls_history-reuse_requests = zcl_ai_reuse_requests=>list( abap_true ).
            ENDIF.
            IF mv_reuse_detail IS NOT INITIAL.
              ls_history-reuse_detail = zcl_ai_reuse_requests=>load( mv_reuse_detail ).
              ls_history-reuse_legacy_zip = boolc( ls_history-reuse_detail-content IS NOT INITIAL ).
              CLEAR ls_history-reuse_detail-content.
              ls_history-reuse_delivery = zcl_ai_reuse_requests=>delivery( mv_reuse_detail ).
            ENDIF.
            IF mv_reuse_dialog = abap_false.
              ls_history-reuse_reviewer = zcl_ai_reuse_requests=>is_reviewer( ).
            ENDIF.
            IF ls_history-reuse_reviewer = abap_true.
              ls_history-reuse_approvals = zcl_ai_reuse_requests=>approvals( ).
              ls_history-reuse_candidates = zcl_ai_tool_catalog=>managed( ).
            ENDIF.
          ENDIF.
          ls_history-files = lcl_chat_session=>transcript_files( ms_saved ).
        ENDIF.
        lv_status = mv_status.
        IF mv_save_error IS NOT INITIAL.
          IF lv_status IS NOT INITIAL.
            lv_status = lv_status && ` `.
          ENDIF.
          lv_status = lv_status && '会话未保存。' && mv_save_error.
        ELSEIF lv_status IS INITIAL AND mt_live_messages IS INITIAL AND ms_saved-interrupted = abap_true.
          lv_status = '上次查证在暂停时归档。如需继续，请重新提交问题。'.
        ENDIF.
        PERFORM display_view USING lt_messages mv_session_no lv_status lv_tools ls_history iv_patch iv_entry_new
                             CHANGING lv_error.
      CATCH cx_root INTO lx_error.
        lv_error = lx_error->get_text( ).
    ENDTRY.
    IF lv_error IS NOT INITIAL.
      IF iv_entry_new = abap_true. CLEAR mv_entry_new_pending. ENDIF.
      " HTML 控件显示失败时，使用 SAP GUI 本身的状态栏。
      MESSAGE lv_error TYPE 'S' DISPLAY LIKE 'E'.
    ENDIF.
  ENDMETHOD.

  METHOD quick_prompt.
    CLEAR: ev_prompt, ev_error.
    DATA(newline) = cl_abap_char_utilities=>newline.
    DATA(program) = iv_program.
    " 允许从其他窗口粘贴时带入的首尾空白，保留命名空间等程序名字符。
    REPLACE ALL OCCURRENCES OF REGEX '^[[:space:]]+|[[:space:]]+$' IN program WITH ``.
    TRANSLATE program TO UPPER CASE.
    IF program IS INITIAL.
      ev_error = '请输入程序名。'.
      RETURN.
    ENDIF.
    FIND REGEX '[[:space:]]' IN program.
    IF sy-subrc = 0 OR strlen( program ) > 40.
      ev_error = '程序名最多 40 个字符，不能包含空白。'.
      RETURN.
    ENDIF.
    ev_prompt = '请使用 READ_SOURCE 读取 SAP ABAP 程序源码，分析主要功能、核心处理流程、关键调用和潜在风险。'
      && newline && '程序名：' && program.
    " 只检查描述是否有可见文字，传给模型的正文保留原始缩进和换行。
    FIND REGEX '[^[:space:]]' IN iv_detail.
    IF sy-subrc = 0.
      ev_prompt = ev_prompt && newline && '补充说明：' && newline && iv_detail.
    ENDIF.
  ENDMETHOD.

  METHOD close.
    reset_session( ).
    PERFORM close_view.
    clear_attachment( ).
    CLEAR: mv_open, mv_busy, mt_sessions, mv_session_list_ok, mv_view_token, mv_send_ticket, mv_ticket_used.
    CLEAR mv_entry_new_pending.
  ENDMETHOD.
ENDCLASS.
