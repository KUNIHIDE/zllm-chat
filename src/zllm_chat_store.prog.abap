" 会话存档的主键和锁范围始终来自当前 SAP 客户端与用户。
CLASS lcl_chat_store DEFINITION FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CONSTANTS gc_extended_font_scale TYPE i VALUE 250.
    TYPES: BEGIN OF ty_entry,
             conv_id TYPE sysuuid_c32,
             updated_at TYPE timestampl,
             title TYPE zllm_chat_hist-title,
             revision TYPE i,
             pinned TYPE abap_bool,
             deep_mode TYPE abap_bool,
             review_enabled TYPE abap_bool,
           END OF ty_entry,
           ty_entries TYPE STANDARD TABLE OF ty_entry WITH EMPTY KEY.

    CLASS-METHODS read_page EXPORTING et_entries TYPE ty_entries ev_error TYPE string.
    CLASS-METHODS load IMPORTING iv_id TYPE sysuuid_c32
      EXPORTING es_entry TYPE ty_entry es_snapshot TYPE lcl_chat_session=>ty_snapshot ev_error TYPE string
        et_run_logs TYPE zcl_ai_chat_async_pipe=>ty_run_logs et_muted_deployments TYPE lcl_chat_session=>ty_skill_names.
    CLASS-METHODS save IMPORTING is_snapshot TYPE lcl_chat_session=>ty_snapshot
        it_run_logs TYPE zcl_ai_chat_async_pipe=>ty_run_logs OPTIONAL
        is_deep_start TYPE zcl_ai_chat_async_pipe=>ty_deep_link OPTIONAL iv_deep_result TYPE sysuuid_c32 OPTIONAL
        iv_file_source TYPE sysuuid_c32 OPTIONAL
        it_muted_deployments TYPE lcl_chat_session=>ty_skill_names OPTIONAL
      EXPORTING ev_error TYPE string
      CHANGING cs_entry TYPE ty_entry.
    CLASS-METHODS download_file IMPORTING iv_id TYPE sysuuid_c32 iv_file TYPE sysuuid_c32
      EXPORTING es_file TYPE zcl_ai_chat_files=>ty_blob ev_error TYPE string.
    CLASS-METHODS write_files IMPORTING is_snapshot TYPE lcl_chat_session=>ty_snapshot iv_id TYPE sysuuid_c32
      iv_source TYPE sysuuid_c32 OPTIONAL RETURNING VALUE(rv_error) TYPE string.
    CLASS-METHODS discard_deep IMPORTING is_entry TYPE ty_entry iv_task TYPE sysuuid_c32 RETURNING VALUE(rv_error) TYPE string.
    CLASS-METHODS remove IMPORTING is_entry TYPE ty_entry RETURNING VALUE(rv_error) TYPE string.
    CLASS-METHODS set_pinned IMPORTING is_entry TYPE ty_entry iv_pinned TYPE abap_bool
      EXPORTING es_entry TYPE ty_entry ev_error TYPE string.
    CLASS-METHODS set_selected_skills IMPORTING is_entry TYPE ty_entry it_names TYPE lcl_chat_session=>ty_skill_names
        it_muted_deployments TYPE lcl_chat_session=>ty_skill_names OPTIONAL
      EXPORTING es_entry TYPE ty_entry ev_error TYPE string.
    CLASS-METHODS set_deep_mode IMPORTING iv_id TYPE sysuuid_c32 iv_deep TYPE abap_bool
        iv_review_enabled TYPE abap_bool OPTIONAL
      RETURNING VALUE(rv_error) TYPE string.
    CLASS-METHODS get_font_scale RETURNING VALUE(rv_scale) TYPE i.
    CLASS-METHODS save_font_scale IMPORTING iv_scale TYPE i RETURNING VALUE(rv_error) TYPE string.

  PRIVATE SECTION.
    TYPES: BEGIN OF ty_key,
             owner TYPE syuname,
             conv_id TYPE sysuuid_c32,
           END OF ty_key,
           ty_ids TYPE STANDARD TABLE OF sysuuid_c32 WITH EMPTY KEY,
           BEGIN OF ty_saved_message,
             role TYPE c LENGTH 1,
             content TYPE string,
           END OF ty_saved_message,
           ty_saved_messages TYPE STANDARD TABLE OF ty_saved_message WITH EMPTY KEY,
           BEGIN OF ty_saved_hint,
             kind TYPE string,
             name TYPE string,
           END OF ty_saved_hint,
           BEGIN OF ty_saved_clarification,
             decision TYPE string,
             investigation TYPE string,
             entry_hints TYPE STANDARD TABLE OF ty_saved_hint WITH EMPTY KEY,
             action TYPE string,
             goal TYPE string,
             conditions TYPE string,
             package_name TYPE string,
             clarification TYPE string,
           END OF ty_saved_clarification,
           BEGIN OF ty_v1_snapshot,
             messages TYPE ty_saved_messages,
             interrupted TYPE abap_bool,
           END OF ty_v1_snapshot,
           BEGIN OF ty_v2_snapshot,
             messages TYPE ty_saved_messages,
             interrupted TYPE abap_bool,
             clarification TYPE ty_saved_clarification,
           END OF ty_v2_snapshot,
           BEGIN OF ty_v3_snapshot,
             messages TYPE ty_saved_messages,
             interrupted TYPE abap_bool,
             clarification TYPE ty_saved_clarification,
             selected_skills TYPE STANDARD TABLE OF string WITH EMPTY KEY,
           END OF ty_v3_snapshot.

    CONSTANTS gc_format TYPE i VALUE 4.
    CONSTANTS gc_max_saved TYPE i VALUE 20.
    CONSTANTS gc_max_pinned TYPE i VALUE 10.
    CONSTANTS gc_conflict TYPE string VALUE '会话已在其他窗口更新或删除。请重新打开，或将本窗口内容另存为新会话。'.
    CONSTANTS gc_deep_pending TYPE string VALUE '此会话有待取回的深度查证，请先打开原会话处理。'.
    CONSTANTS gc_default_font_scale TYPE i VALUE 100.
    CONSTANTS gc_font_connection TYPE dbcon-con_name VALUE 'R/3*ZAIFONT'.

    CLASS-METHODS read_header IMPORTING iv_id TYPE sysuuid_c32 RETURNING VALUE(rs_entry) TYPE ty_entry
      RAISING cx_sy_open_sql_db.
    CLASS-METHODS read_snapshot IMPORTING iv_id TYPE sysuuid_c32
      EXPORTING es_snapshot TYPE lcl_chat_session=>ty_snapshot ev_error TYPE string.
    CLASS-METHODS read_run_logs IMPORTING iv_id TYPE sysuuid_c32
      RETURNING VALUE(rt_logs) TYPE zcl_ai_chat_async_pipe=>ty_run_logs.
    CLASS-METHODS read_muted_deployments IMPORTING iv_id TYPE sysuuid_c32
      RETURNING VALUE(rt_names) TYPE lcl_chat_session=>ty_skill_names.
    CLASS-METHODS write_snapshot IMPORTING is_entry TYPE ty_entry is_snapshot TYPE lcl_chat_session=>ty_snapshot
      it_run_logs TYPE zcl_ai_chat_async_pipe=>ty_run_logs OPTIONAL
      it_muted_deployments TYPE lcl_chat_session=>ty_skill_names OPTIONAL
      RETURNING VALUE(rv_error) TYPE string.
    CLASS-METHODS choose_victims EXPORTING et_victims TYPE ty_ids ev_error TYPE string
      RAISING cx_sy_open_sql_db.
    CLASS-METHODS valid_snapshot IMPORTING is_snapshot TYPE lcl_chat_session=>ty_snapshot
      RETURNING VALUE(rv_valid) TYPE abap_bool.
    CLASS-METHODS lock_owner IMPORTING iv_mode TYPE enqmode RETURNING VALUE(rv_error) TYPE string.
    CLASS-METHODS unlock_owner IMPORTING iv_mode TYPE enqmode.
    CLASS-METHODS finish_write IMPORTING iv_error TYPE string.
    CLASS-METHODS valid_font_scale IMPORTING iv_scale TYPE i RETURNING VALUE(rv_valid) TYPE abap_bool.
ENDCLASS.

CLASS lcl_chat_store IMPLEMENTATION.
  METHOD get_font_scale.
    rv_scale = gc_default_font_scale.
    TRY.
        DATA stored_scale TYPE zai_user_pref-font_scale.
        SELECT SINGLE font_scale FROM zai_user_pref INTO stored_scale WHERE uname = sy-uname.
        IF sy-subrc = 0 AND valid_font_scale( stored_scale ) = abap_true.
          rv_scale = stored_scale.
        ENDIF.
      CATCH cx_sy_open_sql_db.
        rv_scale = gc_default_font_scale.
    ENDTRY.
  ENDMETHOD.

  METHOD save_font_scale.
    IF valid_font_scale( iv_scale ) = abap_false.
      rv_error = '字号设置无效。'.
      RETURN.
    ENDIF.
    DATA(row) = VALUE zai_user_pref( mandt = sy-mandt uname = sy-uname font_scale = iv_scale ).
    rv_error = '无法保存字号设置，请重试。'.
    TRY.
        " 只在字号专用连接提交这条个人设置，保留调用者的 SAP LUW。
        MODIFY zai_user_pref CONNECTION (gc_font_connection) FROM row.
        IF sy-subrc = 0.
          COMMIT CONNECTION (gc_font_connection).
          CLEAR rv_error.
        ELSE.
          ROLLBACK CONNECTION (gc_font_connection).
        ENDIF.
      CATCH cx_sy_open_sql_db.
        TRY.
            ROLLBACK CONNECTION (gc_font_connection).
          CATCH cx_sy_open_sql_db.
            RETURN.
        ENDTRY.
    ENDTRY.
  ENDMETHOD.

  METHOD valid_font_scale.
    rv_valid = boolc( iv_scale = 85 OR iv_scale = gc_default_font_scale OR iv_scale = 115
                      OR iv_scale = 130 OR iv_scale = 150 OR iv_scale = 175 OR iv_scale = 200
                      OR iv_scale = gc_extended_font_scale ).
  ENDMETHOD.

  METHOD read_page.
    CLEAR: et_entries, ev_error.
    TRY.
        SELECT conv_id updated_at title revision pinned FROM zllm_chat_hist
          INTO CORRESPONDING FIELDS OF TABLE et_entries UP TO gc_max_saved ROWS
          WHERE relid = 'CH' AND owner = sy-uname AND srtf2 = 0
          ORDER BY updated_at DESCENDING conv_id DESCENDING.
      CATCH cx_sy_open_sql_db.
        CLEAR et_entries.
        ev_error = '读取会话列表失败，请重试。'.
    ENDTRY.
  ENDMETHOD.

  METHOD read_header.
    SELECT SINGLE conv_id updated_at title revision pinned FROM zllm_chat_hist
      INTO CORRESPONDING FIELDS OF rs_entry WHERE relid = 'CH' AND owner = sy-uname AND conv_id = iv_id AND srtf2 = 0.
    CHECK sy-subrc = 0.
    DATA(ls_key) = VALUE ty_key( owner = sy-uname conv_id = iv_id ).
    " 偏好与消息快照分开保存。旧档只恢复已有字段，缺省关闭复核。
    IMPORT deep_mode = rs_entry-deep_mode review_enabled = rs_entry-review_enabled
      FROM DATABASE zllm_chat_hist(ch) ID ls_key.
    rs_entry-deep_mode = boolc( rs_entry-deep_mode = abap_true ).
    rs_entry-review_enabled = boolc( rs_entry-review_enabled = abap_true ).
  ENDMETHOD.

  METHOD read_run_logs.
    DATA(ls_key) = VALUE ty_key( owner = sy-uname conv_id = iv_id ).
    IMPORT run_logs = rt_logs FROM DATABASE zllm_chat_hist(ch) ID ls_key.
  ENDMETHOD.

  METHOD read_snapshot.
    DATA(ls_key) = VALUE ty_key( owner = sy-uname conv_id = iv_id ).
    DATA lv_format TYPE i.
    DATA ls_cluster TYPE zllm_chat_hist.
    IMPORT format = lv_format FROM DATABASE zllm_chat_hist(ch) TO ls_cluster ID ls_key.
    IF sy-subrc <> 0.
      ev_error = '会话存档不可读取。'.
      RETURN.
    ENDIF.
    CASE lv_format.
      WHEN 1.
        DATA ls_legacy TYPE ty_v1_snapshot.
        IMPORT snapshot = ls_legacy FROM DATABASE zllm_chat_hist(ch) TO ls_cluster ID ls_key.
        IF sy-subrc = 0.
          es_snapshot-messages = ls_legacy-messages.
          es_snapshot-interrupted = ls_legacy-interrupted.
        ENDIF.
      WHEN 2.
        DATA ls_saved TYPE ty_v2_snapshot.
        IMPORT snapshot = ls_saved FROM DATABASE zllm_chat_hist(ch) TO ls_cluster ID ls_key.
        IF sy-subrc = 0.
          es_snapshot-messages = ls_saved-messages.
          es_snapshot-interrupted = ls_saved-interrupted.
          es_snapshot-clarification = ls_saved-clarification.
        ENDIF.
      WHEN 3 OR gc_format.
        DATA ls_latest TYPE ty_v3_snapshot.
        IMPORT snapshot = ls_latest FROM DATABASE zllm_chat_hist(ch) TO ls_cluster ID ls_key.
        IF sy-subrc = 0.
          es_snapshot-messages = ls_latest-messages.
          es_snapshot-interrupted = ls_latest-interrupted.
          es_snapshot-clarification = ls_latest-clarification.
          es_snapshot-selected_skills = ls_latest-selected_skills.
        ENDIF.
    ENDCASE.
    IF valid_snapshot( es_snapshot ) = abap_false.
      ev_error = '会话存档格式无法读取，请联系管理员。'.
    ENDIF.
  ENDMETHOD.

  METHOD read_muted_deployments.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = iv_id ).
    IMPORT muted_deployments = rt_names FROM DATABASE zllm_chat_hist(ch) ID key.
  ENDMETHOD.

  METHOD write_snapshot.
    DATA ls_saved TYPE ty_v3_snapshot.
    ls_saved-messages = is_snapshot-messages.
    ls_saved-interrupted = is_snapshot-interrupted.
    ls_saved-clarification = is_snapshot-clarification.
    ls_saved-selected_skills = is_snapshot-selected_skills.
    DATA ls_row TYPE zllm_chat_hist.
    MOVE-CORRESPONDING is_entry TO ls_row.
    DATA(ls_key) = VALUE ty_key( owner = sy-uname conv_id = is_entry-conv_id ).
    " 展示用的执行记录单独归档，模型快照的结构与上下文保持原样。
    DATA(logs) = read_run_logs( is_entry-conv_id ).
    LOOP AT it_run_logs INTO DATA(log).
      MODIFY TABLE logs FROM log.
      IF sy-subrc <> 0. INSERT log INTO TABLE logs. ENDIF.
    ENDLOOP.
    DATA muted TYPE lcl_chat_session=>ty_skill_names.
    IF it_muted_deployments IS SUPPLIED. muted = it_muted_deployments.
    ELSE. muted = read_muted_deployments( is_entry-conv_id ). ENDIF.
    EXPORT format = gc_format snapshot = ls_saved deep_mode = is_entry-deep_mode review_enabled = is_entry-review_enabled
      run_logs = logs muted_deployments = muted
      TO DATABASE zllm_chat_hist(ch) FROM ls_row ID ls_key COMPRESSION ON.
    IF sy-subrc <> 0. rv_error = '会话存档写入失败，请重试。'. ENDIF.
  ENDMETHOD.

  METHOD load.
    CLEAR: es_entry, es_snapshot, ev_error, et_run_logs, et_muted_deployments.
    IF iv_id IS INITIAL.
      ev_error = '当前账号没有这条已保存会话。'.
      RETURN.
    ENDIF.
    ev_error = lock_owner( 'S' ).
    CHECK ev_error IS INITIAL.
    TRY.
        es_entry = read_header( iv_id ).
        IF es_entry-revision > 0.
          read_snapshot( EXPORTING iv_id = iv_id IMPORTING es_snapshot = es_snapshot ev_error = ev_error ).
          IF ev_error IS INITIAL AND et_run_logs IS REQUESTED. et_run_logs = read_run_logs( iv_id ). ENDIF.
          IF ev_error IS INITIAL AND et_muted_deployments IS REQUESTED. et_muted_deployments = read_muted_deployments( iv_id ). ENDIF.
        ELSE.
          ev_error = '当前账号没有这条已保存会话。'.
        ENDIF.
      CATCH cx_root.
        ev_error = '读取会话存档失败，请重试。'.
    ENDTRY.
    unlock_owner( 'S' ).
    IF ev_error IS NOT INITIAL.
      CLEAR: es_entry, es_snapshot, et_run_logs, et_muted_deployments.
    ENDIF.
  ENDMETHOD.

  METHOD write_files.
    DATA(cards) = lcl_chat_session=>transcript_files( is_snapshot ).
    CHECK cards IS NOT INITIAL.
    IF lines( cards ) > zcl_ai_chat_files=>max_files_per_session.
      rv_error = '此会话的下载文件数量已达上限。'. RETURN.
    ENDIF.
    DATA(existing) = zcl_ai_chat_files=>archive( iv_id ).
    DATA copied TYPE zcl_ai_chat_files=>ty_blobs.
    IF iv_source IS NOT INITIAL AND iv_source <> iv_id.
      copied = zcl_ai_chat_files=>archive( iv_source ).
    ENDIF.
    DATA blobs TYPE zcl_ai_chat_files=>ty_blobs.
    DATA staged TYPE STANDARD TABLE OF sysuuid_c32 WITH EMPTY KEY.
    DATA(bytes) = 0.
    LOOP AT cards INTO DATA(card).
      READ TABLE existing WITH TABLE KEY file-id = card-file-id INTO DATA(blob).
      IF sy-subrc <> 0.
        READ TABLE copied WITH TABLE KEY file-id = card-file-id INTO blob.
      ENDIF.
      IF sy-subrc <> 0.
        IF card-file-from_answer = abap_true.
          blob-file = card-file.
          DATA(answer) = lcl_chat_session=>answer_for_file( is_transcript = is_snapshot iv_question = card-question ).
          blob-body = zcl_ai_chat_files=>make_text( answer ).
        ELSE.
          blob = zcl_ai_chat_files=>pending( card-file-id ).
          APPEND card-file-id TO staged.
        ENDIF.
      ENDIF.
      IF blob-file-id <> card-file-id OR blob-body IS INITIAL.
        rv_error = '无法归档下载文件，文件内容为空、超限或已过期。'. RETURN.
      ENDIF.
      blob-file-bytes = xstrlen( blob-body ).
      bytes = bytes + blob-file-bytes.
      IF bytes > zcl_ai_chat_files=>max_archive_bytes.
        rv_error = '此会话的文件已超过 8 MiB。'. RETURN.
      ENDIF.
      INSERT blob INTO TABLE blobs.
    ENDLOOP.
    IF blobs <> existing.
      IF zcl_ai_chat_files=>save_archive( conversation = iv_id blobs = blobs ) <> abap_true.
        rv_error = '下载文件归档失败，请重试。'. RETURN.
      ENDIF.
      LOOP AT staged INTO DATA(file_id).
        zcl_ai_chat_files=>clear_pending( file_id ).
      ENDLOOP.
    ENDIF.
  ENDMETHOD.

  METHOD download_file.
    CLEAR: es_file, ev_error.
    ev_error = '此会话中没有可下载的文件。'.
    CHECK zcl_ai_chat_files=>valid_id( iv_id ) = abap_true AND zcl_ai_chat_files=>valid_id( iv_file ) = abap_true.
    DATA(lock_error) = lock_owner( 'S' ).
    IF lock_error IS NOT INITIAL. ev_error = lock_error. RETURN. ENDIF.
    TRY.
        DATA(entry) = read_header( iv_id ).
        IF entry-revision > 0.
          read_snapshot( EXPORTING iv_id = iv_id IMPORTING es_snapshot = DATA(snapshot) ev_error = DATA(read_error) ).
          DATA(cards) = lcl_chat_session=>transcript_files( snapshot ).
          IF read_error IS INITIAL AND line_exists( cards[ file-id = iv_file ] ).
            DATA(files) = zcl_ai_chat_files=>archive( iv_id ).
            READ TABLE files WITH TABLE KEY file-id = iv_file INTO es_file.
            IF sy-subrc = 0 AND es_file-body IS NOT INITIAL. CLEAR ev_error. ENDIF.
          ENDIF.
        ENDIF.
      CATCH cx_root.
        CLEAR es_file.
        ev_error = '暂时无法读取归档文件。'.
    ENDTRY.
    unlock_owner( 'S' ).
  ENDMETHOD.

  METHOD choose_victims.
    DATA lv_count TYPE i.
    SELECT COUNT( * ) FROM zllm_chat_hist INTO lv_count WHERE relid = 'CH' AND owner = sy-uname AND srtf2 = 0.
    IF lv_count > gc_max_saved.
      ev_error = '旧存档超过 20 条，请先整理已有会话。'.
      RETURN.
    ENDIF.
    DATA(lv_excess) = lv_count + 1 - gc_max_saved.
    CHECK lv_excess > 0.
    DATA(candidates) = VALUE ty_ids( ).
    SELECT conv_id FROM zllm_chat_hist INTO TABLE candidates UP TO gc_max_saved ROWS
      WHERE relid = 'CH' AND owner = sy-uname AND srtf2 = 0 AND ( pinned = space OR pinned IS NULL )
      ORDER BY updated_at ASCENDING conv_id ASCENDING.
    LOOP AT candidates INTO DATA(candidate).
      CHECK zcl_ai_chat_async_pipe=>has_deep_link( candidate ) = abap_false.
      APPEND candidate TO et_victims.
      IF lines( et_victims ) = lv_excess. EXIT. ENDIF.
    ENDLOOP.
    IF lines( et_victims ) <> lv_excess.
      ev_error = '可淘汰的未置顶会话不足，请先处理待取回的查证或取消部分置顶。'.
    ENDIF.
  ENDMETHOD.

  METHOD save.
    CLEAR ev_error.
    IF valid_snapshot( is_snapshot ) = abap_false.
      ev_error = '会话内容为空或超出存档容量。'.
      RETURN.
    ENDIF.
    DATA(ls_next) = cs_entry.
    DATA lt_victims TYPE ty_ids.

    ev_error = lock_owner( 'E' ).
    CHECK ev_error IS INITIAL.
    TRY.
        IF ls_next-conv_id IS INITIAL.
          CLEAR: ls_next-updated_at, ls_next-title, ls_next-revision, ls_next-pinned.
          choose_victims( IMPORTING et_victims = lt_victims ev_error = ev_error ).
          IF ev_error IS INITIAL.
            ls_next-conv_id = cl_system_uuid=>create_uuid_c32_static( ).
            IF read_header( ls_next-conv_id ) IS NOT INITIAL.
              ev_error = '无法分配会话编号，请重试保存。'.
            ENDIF.
            DATA(lv_title) = is_snapshot-messages[ 1 ]-content.
            REPLACE ALL OCCURRENCES OF REGEX '[[:space:]]+' IN lv_title WITH ` `.
            CONDENSE lv_title.
            ls_next-title = lv_title.
          ENDIF.
        ELSE.
          ls_next = read_header( cs_entry-conv_id ).
          IF ls_next-revision <= 0 OR ls_next-revision <> cs_entry-revision.
            ev_error = gc_conflict.
          ENDIF.
        ENDIF.
        IF ev_error IS INITIAL.
          IF iv_deep_result IS NOT INITIAL.
            DATA(link) = zcl_ai_chat_async_pipe=>read_deep_link( ls_next-conv_id ).
            IF link-task_id <> iv_deep_result OR link-state <> 'D' OR link-revision <> ls_next-revision.
              ev_error = gc_conflict.
            ENDIF.
          ELSEIF zcl_ai_chat_async_pipe=>has_deep_link( ls_next-conv_id ) = abap_true.
            ev_error = gc_deep_pending.
          ENDIF.
        ENDIF.
        IF ev_error IS INITIAL.
          " 同一账号的新增、淘汰与置顶共享短锁；写入和淘汰必须同进同退。
          IF lines( is_snapshot-messages ) >= 2 AND is_snapshot-messages[ 2 ]-role = 'M'.
            ls_next-title = '个人记忆'.
          ENDIF.
          GET TIME STAMP FIELD ls_next-updated_at.
          ADD 1 TO ls_next-revision.
          IF it_muted_deployments IS SUPPLIED.
            ev_error = write_snapshot( is_entry = ls_next is_snapshot = is_snapshot it_run_logs = it_run_logs
              it_muted_deployments = it_muted_deployments ).
          ELSE.
            ev_error = write_snapshot( is_entry = ls_next is_snapshot = is_snapshot it_run_logs = it_run_logs ).
          ENDIF.
          IF ev_error IS INITIAL.
            ev_error = write_files( is_snapshot = is_snapshot iv_id = ls_next-conv_id iv_source = iv_file_source ).
          ENDIF.
          IF ev_error IS INITIAL AND is_deep_start IS NOT INITIAL.
            link = is_deep_start.
            link-revision = ls_next-revision.
            IF zcl_ai_chat_async_pipe=>write_deep_link( conversation_id = ls_next-conv_id link = link ) <> abap_true.
              ev_error = '无法记录会话的深度查证任务。'.
            ENDIF.
          ELSEIF ev_error IS INITIAL AND iv_deep_result IS NOT INITIAL.
            zcl_ai_chat_async_pipe=>delete_deep_link( ls_next-conv_id ).
          ENDIF.
          IF ev_error IS INITIAL.
            DATA ls_key TYPE ty_key.
            ls_key-owner = sy-uname.
            LOOP AT lt_victims INTO DATA(lv_victim).
              ls_key-conv_id = lv_victim.
              DELETE FROM DATABASE zllm_chat_hist(ch) ID ls_key.
              IF sy-subrc <> 0.
                ev_error = '淘汰旧会话失败，本次存档未写入。'.
                EXIT.
              ENDIF.
              zcl_ai_chat_files=>delete_archive( lv_victim ).
            ENDLOOP.
          ENDIF.
        ENDIF.
      CATCH cx_root.
        ev_error = '会话存档写入失败，请重试。'.
    ENDTRY.
    finish_write( ev_error ).
    IF ev_error IS INITIAL.
      cs_entry = ls_next.
      " 原会话及附件已提交并解锁。临时任务清理使用独立事务，失败留待下次。
      zcl_ai_chat_async_pipe=>sweep_checkpoints( apply = abap_true ).
    ENDIF.
  ENDMETHOD.

  METHOD discard_deep.
    rv_error = lock_owner( 'E' ).
    CHECK rv_error IS INITIAL.
    TRY.
        DATA(link) = zcl_ai_chat_async_pipe=>read_deep_link( is_entry-conv_id ).
        IF link-task_id <> iv_task OR link-revision <> is_entry-revision OR link-state = 'D'.
          rv_error = gc_conflict.
        ELSEIF zcl_ai_chat_async_pipe=>lock_deep_link( is_entry-conv_id ) <> abap_true.
          rv_error = '查证任务仍在处理，请稍候。'.
        ELSE.
          DATA(locked) = zcl_ai_chat_async_pipe=>lock_checkpoint( iv_task ).
          TRY.
              link = zcl_ai_chat_async_pipe=>read_deep_link( is_entry-conv_id ).
              DATA(current) = read_header( is_entry-conv_id ).
              IF locked = abap_false OR link-task_id <> iv_task OR link-revision <> is_entry-revision
                OR current-revision <> link-revision OR link-state = 'D' OR link-state = 'P'
                OR zcl_ai_chat_async_pipe=>queued_deep_link( link ) = abap_true.
                rv_error = gc_conflict.
              ELSEIF zcl_ai_chat_async_pipe=>has_checkpoint_rows( iv_task ) = abap_true.
                rv_error = '已有检查点或模型回执，请重新打开会话核对状态。'.
              ELSEIF link-state = 'E' OR link-state = 'Q' OR link-state = 'R'.
                zcl_ai_chat_async_pipe=>delete_deep_link( is_entry-conv_id ).
              ELSE.
                rv_error = gc_conflict.
              ENDIF.
            CATCH cx_root.
              rv_error = '无法清理失效的任务关联。'.
          ENDTRY.
          finish_write( rv_error ).
          IF locked = abap_true. zcl_ai_chat_async_pipe=>unlock_checkpoint( iv_task ). ENDIF.
          zcl_ai_chat_async_pipe=>unlock_deep_link( is_entry-conv_id ).
          RETURN.
        ENDIF.
      CATCH cx_root.
        rv_error = '无法清理失效的任务关联。'.
    ENDTRY.
    finish_write( rv_error ).
  ENDMETHOD.

  METHOD remove.
    CHECK is_entry-conv_id IS NOT INITIAL.
    rv_error = lock_owner( 'E' ).
    CHECK rv_error IS INITIAL.
    TRY.
        DATA(ls_current) = read_header( is_entry-conv_id ).
        IF ls_current-revision <= 0 OR ls_current-revision <> is_entry-revision.
          rv_error = gc_conflict.
        ELSEIF zcl_ai_chat_async_pipe=>has_deep_link( is_entry-conv_id ) = abap_true.
          rv_error = gc_deep_pending.
        ELSEIF ls_current-pinned = abap_true.
          rv_error = '置顶会话受保护，请先取消置顶。'.
        ELSE.
          DATA(ls_key) = VALUE ty_key( owner = sy-uname conv_id = is_entry-conv_id ).
          DELETE FROM DATABASE zllm_chat_hist(ch) ID ls_key.
          IF sy-subrc <> 0.
            rv_error = '删除会话存档失败，请重试。'.
          ELSE.
            zcl_ai_chat_files=>delete_archive( is_entry-conv_id ).
          ENDIF.
        ENDIF.
      CATCH cx_root.
        rv_error = '删除会话存档失败，请重试。'.
    ENDTRY.
    finish_write( rv_error ).
  ENDMETHOD.

  METHOD set_pinned.
    CLEAR: es_entry, ev_error.
    IF is_entry-conv_id IS INITIAL OR ( iv_pinned <> abap_true AND iv_pinned <> abap_false ).
      ev_error = '请选择一条已保存会话。'.
      RETURN.
    ENDIF.
    ev_error = lock_owner( 'E' ).
    CHECK ev_error IS INITIAL.
    TRY.
        DATA(ls_current) = read_header( is_entry-conv_id ).
        IF ls_current-revision <= 0 OR ls_current-revision <> is_entry-revision.
          ev_error = gc_conflict.
        ELSEIF zcl_ai_chat_async_pipe=>has_deep_link( is_entry-conv_id ) = abap_true.
          ev_error = gc_deep_pending.
        ELSEIF ls_current-pinned <> iv_pinned.
          IF iv_pinned = abap_true.
            DATA lv_count TYPE i.
            SELECT COUNT( * ) FROM zllm_chat_hist INTO lv_count
              WHERE relid = 'CH' AND owner = sy-uname AND srtf2 = 0 AND pinned = abap_true.
            IF lv_count >= gc_max_pinned.
              ev_error = '最多置顶 10 条会话，请先取消一条置顶。'.
            ENDIF.
          ENDIF.
          IF ev_error IS INITIAL.
            ADD 1 TO ls_current-revision.
            UPDATE zllm_chat_hist SET pinned = iv_pinned revision = ls_current-revision
              WHERE relid = 'CH' AND owner = sy-uname AND conv_id = is_entry-conv_id AND srtf2 = 0 AND revision = is_entry-revision.
            IF sy-subrc = 0.
              ls_current-pinned = iv_pinned.
            ELSE.
              ev_error = gc_conflict.
            ENDIF.
          ENDIF.
        ENDIF.
      CATCH cx_root.
        ev_error = '无法更新会话置顶状态，请重试。'.
    ENDTRY.
    finish_write( ev_error ).
    IF ev_error IS INITIAL.
      es_entry = ls_current.
    ENDIF.
  ENDMETHOD.

  METHOD set_selected_skills.
    CLEAR: es_entry, ev_error.
    IF is_entry-conv_id IS INITIAL.
      ev_error = '请选择一条已保存会话。'. RETURN.
    ENDIF.
    ev_error = lock_owner( 'E' ).
    CHECK ev_error IS INITIAL.
    TRY.
        DATA(ls_current) = read_header( is_entry-conv_id ).
        IF ls_current-revision <= 0 OR ls_current-revision <> is_entry-revision.
          ev_error = gc_conflict.
        ELSEIF zcl_ai_chat_async_pipe=>has_deep_link( is_entry-conv_id ) = abap_true.
          ev_error = gc_deep_pending.
        ELSE.
          read_snapshot( EXPORTING iv_id = is_entry-conv_id IMPORTING es_snapshot = DATA(ls_snapshot) ev_error = ev_error ).
          DATA(current_muted) = read_muted_deployments( is_entry-conv_id ).
          DATA(muted) = current_muted.
          IF it_muted_deployments IS SUPPLIED. muted = it_muted_deployments. ENDIF.
          IF ev_error IS INITIAL AND ( ls_snapshot-selected_skills <> it_names OR muted <> current_muted ).
            " 勾选只更新版本与规则标识。聊天时间和消息保持原样。
            ls_snapshot-selected_skills = it_names.
            ADD 1 TO ls_current-revision.
            ev_error = write_snapshot( is_entry = ls_current is_snapshot = ls_snapshot it_muted_deployments = muted ).
          ENDIF.
        ENDIF.
      CATCH cx_root.
        ev_error = '无法保存会话的规则选择，请重试。'.
    ENDTRY.
    finish_write( ev_error ).
    IF ev_error IS INITIAL. es_entry = ls_current. ENDIF.
  ENDMETHOD.

  METHOD set_deep_mode.
    rv_error = lock_owner( 'E' ).
    CHECK rv_error IS INITIAL.
    TRY.
        DATA(entry) = read_header( iv_id ).
        IF entry-revision <= 0.
          rv_error = '当前会话已被删除，无法保存查证模式。'.
        ELSEIF entry-deep_mode <> iv_deep OR ( iv_review_enabled IS SUPPLIED AND entry-review_enabled <> iv_review_enabled ).
          read_snapshot( EXPORTING iv_id = iv_id IMPORTING es_snapshot = DATA(snapshot) ev_error = rv_error ).
          IF rv_error IS INITIAL.
            " 偏好变更不改聊天时间和版本，聊天与技能保存沿用数据库中的最新选择。
            entry-deep_mode = iv_deep.
            IF iv_review_enabled IS SUPPLIED. entry-review_enabled = iv_review_enabled. ENDIF.
            rv_error = write_snapshot( is_entry = entry is_snapshot = snapshot ).
          ENDIF.
        ENDIF.
      CATCH cx_root.
        rv_error = '无法保存当前会话的查证模式。'.
    ENDTRY.
    finish_write( rv_error ).
  ENDMETHOD.

  METHOD valid_snapshot.
    CHECK is_snapshot-messages IS NOT INITIAL AND lines( is_snapshot-messages ) <= 1000.
    CHECK is_snapshot-messages[ 1 ]-role = 'U'.
    DATA lv_size TYPE i.
    DATA previous_role TYPE c LENGTH 1.
    LOOP AT is_snapshot-messages ASSIGNING FIELD-SYMBOL(<ls_message>).
      " 记忆回执只随紧邻的用户问题归档，保持独立角色以便重进时隔离模型历史。
      IF <ls_message>-role = 'M' AND previous_role <> 'U'. RETURN. ENDIF.
      previous_role = <ls_message>-role.
      IF ( <ls_message>-role <> 'M' AND <ls_message>-role <> 'U' AND <ls_message>-role <> 'A' AND <ls_message>-role <> 'Q'
        AND <ls_message>-role <> 'R' AND <ls_message>-role <> 'P' AND <ls_message>-role <> 'E' AND <ls_message>-role <> 'F' )
        OR <ls_message>-content IS INITIAL.
        RETURN.
      ENDIF.
      lv_size = lv_size + strlen( <ls_message>-content ).
      IF lv_size > 4000000.
        RETURN.
      ENDIF.
    ENDLOOP.
    IF is_snapshot-clarification IS NOT INITIAL.
      CHECK is_snapshot-clarification-decision = 'ASK'.
    ENDIF.
    rv_valid = abap_true.
  ENDMETHOD.

  METHOD lock_owner.
    " 只给客户端、存档区和用户名，锁住当前账号所有会话的键值前缀。
    CALL FUNCTION 'ENQUEUE_EZLLM_CHAT_OWNER'
      EXPORTING mode_zllm_chat_hist = iv_mode mandt = sy-mandt relid = 'CH' owner = sy-uname _scope = '1'
      EXCEPTIONS foreign_lock = 1 system_failure = 2 OTHERS = 3.
    CASE sy-subrc.
      WHEN 1. rv_error = '会话正在另一个窗口保存或修改，请重试。'.
      WHEN 2 OR 3. rv_error = '无法锁定会话存档，请重试。'.
    ENDCASE.
  ENDMETHOD.

  METHOD unlock_owner.
    CALL FUNCTION 'DEQUEUE_EZLLM_CHAT_OWNER'
      EXPORTING mode_zllm_chat_hist = iv_mode mandt = sy-mandt relid = 'CH' owner = sy-uname _scope = '1' _synchron = abap_true.
  ENDMETHOD.

  METHOD finish_write.
    IF iv_error IS INITIAL.
      COMMIT WORK.
    ELSE.
      ROLLBACK WORK.
    ENDIF.
    unlock_owner( 'E' ).
  ENDMETHOD.
ENDCLASS.
