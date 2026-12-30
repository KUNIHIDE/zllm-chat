CLASS zcl_ai_chat_async_pipe DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_call,
             id TYPE string,
             name TYPE string,
             arguments_json TYPE string,
           END OF ty_call,
           BEGIN OF ty_message,
             role TYPE string,
             name TYPE string,
             content TYPE string,
             tool_call_id TYPE string,
             tool_calls TYPE STANDARD TABLE OF ty_call WITH EMPTY KEY,
           END OF ty_message,
           ty_messages TYPE STANDARD TABLE OF ty_message WITH EMPTY KEY,
           BEGIN OF ty_request,
             prompt TYPE string,
             resume_of_request TYPE sysuuid_c32,
             conversation_id TYPE sysuuid_c32,
             finish_from_checkpoint TYPE abap_bool,
             image_mime TYPE string,
             image_context TYPE string,
             snapshot_json TYPE string,
             selected_skills TYPE STANDARD TABLE OF string WITH EMPTY KEY,
             skill_snapshot_json TYPE string,
           END OF ty_request,
           BEGIN OF ty_result,
             request_id TYPE sysuuid_c32,
             messages TYPE ty_messages,
             snapshot_json TYPE string,
             registered_tools TYPE string,
             error TYPE string,
             skill_notice TYPE string,
             image_context TYPE string,
             image_consumed TYPE abap_bool,
             paused TYPE abap_bool,
             deep_recoverable TYPE abap_bool,
             deep_checkpoint TYPE abap_bool,
           END OF ty_result,
           BEGIN OF ty_deep_step,
             id TYPE string,
             rounds TYPE i,
             calls TYPE i,
           END OF ty_deep_step,
           BEGIN OF ty_progress_tool,
             round_number TYPE i,
             tool_name TYPE string,
           END OF ty_progress_tool,
           ty_progress_tools TYPE SORTED TABLE OF ty_progress_tool WITH UNIQUE KEY round_number tool_name,
           BEGIN OF ty_progress,
             phase TYPE c LENGTH 8,
             updated_at TYPE timestampl,
             round_number TYPE i,
             tool_name TYPE string,
             image_started TYPE abap_bool,
             model_started TYPE abap_bool,
             summary_started TYPE abap_bool,
             tools TYPE ty_progress_tools,
           END OF ty_progress,
           BEGIN OF ty_run_log,
             question TYPE i,
             deep TYPE abap_bool,
             reconnected TYPE abap_bool,
             progress TYPE ty_progress,
           END OF ty_run_log,
           ty_run_logs TYPE SORTED TABLE OF ty_run_log WITH UNIQUE KEY question,
           BEGIN OF ty_deep_link,
             task_id TYPE sysuuid_c32,
             prompt TYPE string,
             revision TYPE i,
             state TYPE c LENGTH 1,
             updated_at TYPE timestampl,
             progress TYPE ty_progress,
             reply TYPE ty_result,
           END OF ty_deep_link.

    CLASS-METHODS encode_request IMPORTING request TYPE ty_request RETURNING VALUE(payload) TYPE xstring.
    CLASS-METHODS decode_request IMPORTING payload TYPE xstring EXPORTING binding TYPE string
                                 RETURNING VALUE(request) TYPE ty_request.
    CLASS-METHODS encode_result IMPORTING result TYPE ty_result RETURNING VALUE(payload) TYPE xstring.
    CLASS-METHODS decode_result IMPORTING payload TYPE xstring RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS wire_messages IMPORTING messages TYPE zllm_msgs RETURNING VALUE(result) TYPE ty_messages.
    CLASS-METHODS display_messages IMPORTING messages TYPE ty_messages RETURNING VALUE(result) TYPE zllm_msgs.
    CLASS-METHODS valid_request_id IMPORTING request_id TYPE sysuuid_c32 RETURNING VALUE(valid) TYPE abap_bool.
    CLASS-METHODS publish_progress IMPORTING request_id TYPE sysuuid_c32 phase TYPE string
                                             round_number TYPE i DEFAULT 0 tool_name TYPE string OPTIONAL.
    CLASS-METHODS read_progress IMPORTING request_id TYPE sysuuid_c32 RETURNING VALUE(progress) TYPE ty_progress.
    CLASS-METHODS clear_progress IMPORTING request_id TYPE sysuuid_c32.
    CLASS-METHODS seal_skill_snapshot IMPORTING request_id TYPE sysuuid_c32 skill_snapshot_json TYPE string snapshot_json TYPE string OPTIONAL
                                     binding TYPE string OPTIONAL
                                     RETURNING VALUE(valid) TYPE abap_bool.
    CLASS-METHODS consume_skill_snapshot IMPORTING request_id TYPE sysuuid_c32 skill_snapshot_json TYPE string snapshot_json TYPE string OPTIONAL
                                        binding TYPE string OPTIONAL
                                        RETURNING VALUE(valid) TYPE abap_bool.
    CLASS-METHODS clear_skill_snapshot IMPORTING request_id TYPE sysuuid_c32.
    CLASS-METHODS lock_checkpoint IMPORTING request_id TYPE sysuuid_c32 RETURNING VALUE(locked) TYPE abap_bool.
    CLASS-METHODS unlock_checkpoint IMPORTING request_id TYPE sysuuid_c32.
    CLASS-METHODS save_checkpoint IMPORTING request_id TYPE sysuuid_c32 payload TYPE xstring RETURNING VALUE(saved) TYPE abap_bool.
    CLASS-METHODS load_checkpoint IMPORTING request_id TYPE sysuuid_c32 RETURNING VALUE(payload) TYPE xstring.
    TYPES: BEGIN OF ty_sweep,
             examined TYPE i,
             eligible TYPE i,
             removed TYPE i,
             protected TYPE i,
             busy TYPE i,
             uncertain TYPE i,
             more TYPE abap_bool,
           END OF ty_sweep.
    " 独立维护事务。默认只核查，按当前客户端和当前账号逐个任务复核。
    CLASS-METHODS sweep_checkpoints IMPORTING apply TYPE abap_bool DEFAULT abap_false task_id TYPE sysuuid_c32 OPTIONAL
      RETURNING VALUE(stats) TYPE ty_sweep.
    CLASS-METHODS has_deep_link IMPORTING conversation_id TYPE sysuuid_c32 RETURNING VALUE(found) TYPE abap_bool.
    CLASS-METHODS has_checkpoint_rows IMPORTING request_id TYPE sysuuid_c32 RETURNING VALUE(found) TYPE abap_bool.
    CLASS-METHODS latest_checkpoint RETURNING VALUE(request_id) TYPE sysuuid_c32.
    CLASS-METHODS clear_checkpoint IMPORTING request_id TYPE sysuuid_c32.
    CLASS-METHODS save_deep_step IMPORTING request_id TYPE sysuuid_c32 step TYPE ty_deep_step
      RETURNING VALUE(saved) TYPE abap_bool.
    CLASS-METHODS load_deep_step IMPORTING request_id TYPE sysuuid_c32 RETURNING VALUE(step) TYPE ty_deep_step.
    CLASS-METHODS deep_binding IMPORTING request TYPE ty_request RETURNING VALUE(binding) TYPE string.
    CLASS-METHODS lock_deep_link IMPORTING conversation_id TYPE sysuuid_c32 RETURNING VALUE(locked) TYPE abap_bool.
    CLASS-METHODS unlock_deep_link IMPORTING conversation_id TYPE sysuuid_c32.
    CLASS-METHODS read_deep_link IMPORTING conversation_id TYPE sysuuid_c32 RETURNING VALUE(link) TYPE ty_deep_link.
    CLASS-METHODS write_deep_link IMPORTING conversation_id TYPE sysuuid_c32 link TYPE ty_deep_link
      RETURNING VALUE(saved) TYPE abap_bool RAISING cx_sy_open_sql_db.
    CLASS-METHODS delete_deep_link IMPORTING conversation_id TYPE sysuuid_c32 RAISING cx_sy_open_sql_db.
    CLASS-METHODS linked_conversation IMPORTING task_id TYPE sysuuid_c32 RETURNING VALUE(conversation_id) TYPE sysuuid_c32.
    CLASS-METHODS queued_deep_link IMPORTING link TYPE ty_deep_link RETURNING VALUE(queued) TYPE abap_bool.
    CLASS-METHODS set_worker_context.
    CLASS-METHODS effective_tcode RETURNING VALUE(result) TYPE sy-tcode.

  PRIVATE SECTION.
    TYPES: BEGIN OF ty_key,
             owner TYPE syuname,
             conv_id TYPE sysuuid_c32,
           END OF ty_key,
           BEGIN OF ty_skill_seal,
             digest TYPE string,
             created_at TYPE timestampl,
           END OF ty_skill_seal.
    CLASS-DATA gv_worker_context TYPE abap_bool.
    CONSTANTS gc_checkpoint_ttl TYPE i VALUE 86400.
    CONSTANTS gc_sweep_limit TYPE i VALUE 16.
    CONSTANTS gc_checkpoint_format TYPE i VALUE 1.
    CONSTANTS gc_checkpoint_size TYPE i VALUE 4194304.
    CONSTANTS gc_queued_seconds TYPE i VALUE 30.
    CLASS-METHODS task_retained IMPORTING request_id TYPE sysuuid_c32 cutoff TYPE timestampl
      RETURNING VALUE(keep) TYPE abap_bool.
    CLASS-METHODS checkpoint_cutoff RETURNING VALUE(cutoff) TYPE timestampl.
ENDCLASS.

CLASS zcl_ai_chat_async_pipe IMPLEMENTATION.
  METHOD encode_request.
    payload = cl_abap_codepage=>convert_to( source = zcl_llm_common=>to_json( data = request compress = abap_false )
                                           codepage = 'UTF-8' ).
  ENDMETHOD.

  METHOD decode_request.
    CHECK payload IS NOT INITIAL.
    DATA(json) = cl_abap_codepage=>convert_from( source = payload codepage = 'UTF-8' ).
    " 旧请求按原封存串核验一次。旧标志只参与绑定校验，不进入会话及新请求。
    DATA BEGIN OF wire.
    INCLUDE TYPE ty_request.
    DATA review_enabled TYPE abap_bool.
    DATA END OF wire.
    zcl_llm_common=>from_json( EXPORTING json = json CHANGING data = wire ).
    MOVE-CORRESPONDING wire TO request.
    binding = deep_binding( request ).
    IF wire-review_enabled = abap_true. binding = binding && '/REVIEW'. ENDIF.
  ENDMETHOD.

  METHOD encode_result.
    payload = cl_abap_codepage=>convert_to( source = zcl_llm_common=>to_json( data = result compress = abap_false )
                                           codepage = 'UTF-8' ).
  ENDMETHOD.

  METHOD decode_result.
    CHECK payload IS NOT INITIAL.
    DATA(json) = cl_abap_codepage=>convert_from( source = payload codepage = 'UTF-8' ).
    zcl_llm_common=>from_json( EXPORTING json = json CHANGING data = result ).
  ENDMETHOD.

  METHOD wire_messages.
    LOOP AT messages ASSIGNING FIELD-SYMBOL(<source>).
      CHECK <source>-role = zif_llm_client=>role_user OR <source>-role = zif_llm_client=>role_assistant
         OR <source>-role = zif_llm_client=>role_tool.
      APPEND VALUE #( role = <source>-role name = <source>-name content = <source>-content
                      tool_call_id = <source>-tool_call_id ) TO result ASSIGNING FIELD-SYMBOL(<target>).
      LOOP AT <source>-tool_calls ASSIGNING FIELD-SYMBOL(<call>).
        APPEND VALUE #( id = <call>-id name = <call>-function-name arguments_json = <call>-function-json_response )
          TO <target>-tool_calls.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD display_messages.
    LOOP AT messages ASSIGNING FIELD-SYMBOL(<source>).
      APPEND VALUE #( role = <source>-role name = <source>-name content = <source>-content
                      tool_call_id = <source>-tool_call_id ) TO result ASSIGNING FIELD-SYMBOL(<target>).
      LOOP AT <source>-tool_calls ASSIGNING FIELD-SYMBOL(<call>).
        APPEND VALUE #( id = <call>-id type = zif_llm_tool=>type_function
          function-name = <call>-name function-json_response = <call>-arguments_json )
          TO <target>-tool_calls.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD valid_request_id.
    FIND REGEX '^[A-Fa-f0-9]{32}$' IN request_id.
    valid = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD publish_progress.
    CHECK valid_request_id( request_id ) = abap_true.
    CHECK phase = 'PREPARE' OR phase = 'IMAGE' OR phase = 'MODEL' OR phase = 'TOOLS' OR phase = 'SUMMARY'.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    DATA(progress) = read_progress( request_id ).
    progress-phase = phase.
    CLEAR: progress-round_number, progress-tool_name.
    CASE phase.
      WHEN 'IMAGE'. progress-image_started = abap_true.
      WHEN 'MODEL'. progress-model_started = abap_true.
      WHEN 'SUMMARY'. progress-summary_started = abap_true.
    ENDCASE.
    IF phase = 'TOOLS' AND round_number BETWEEN 1 AND 999.
      FIND REGEX '^[A-Z0-9_]{1,40}$' IN tool_name.
      IF sy-subrc = 0.
        progress-round_number = round_number.
        progress-tool_name = tool_name.
        IF lines( progress-tools ) < 100.
          INSERT VALUE #( round_number = round_number tool_name = tool_name ) INTO TABLE progress-tools.
        ENDIF.
      ENDIF.
    ENDIF.
    GET TIME STAMP FIELD progress-updated_at.
    DATA row TYPE zllm_chat_hist.
    TRY.
        EXPORT progress = progress TO SHARED BUFFER zllm_chat_hist(ar) FROM row ID key.
      CATCH cx_root.
        " 进度提示可丢失，异步请求结果通过 RFC 接收。
    ENDTRY.
  ENDMETHOD.

  METHOD read_progress.
    CHECK valid_request_id( request_id ) = abap_true.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    DATA row TYPE zllm_chat_hist.
    DATA now TYPE timestampl.
    TRY.
        IMPORT progress = progress FROM SHARED BUFFER zllm_chat_hist(ar) TO row ID key.
        IF sy-subrc <> 0 OR progress-updated_at IS INITIAL. CLEAR progress. RETURN. ENDIF.
        GET TIME STAMP FIELD now.
        IF cl_abap_tstmp=>subtract( tstmp1 = now tstmp2 = progress-updated_at ) > 600.
          CLEAR progress.
        ENDIF.
      CATCH cx_root.
        CLEAR progress.
    ENDTRY.
  ENDMETHOD.

  METHOD clear_progress.
    CHECK valid_request_id( request_id ) = abap_true.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    TRY.
        DELETE FROM SHARED BUFFER zllm_chat_hist(ar) ID key.
      CATCH cx_root.
    ENDTRY.
  ENDMETHOD.

  METHOD seal_skill_snapshot.
    CHECK valid_request_id( request_id ) = abap_true AND skill_snapshot_json IS NOT INITIAL.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    DATA seal TYPE ty_skill_seal.
    DATA row TYPE zllm_chat_hist.
    TRY.
        DATA(sealed_text) = |{ strlen( skill_snapshot_json ) }:{ skill_snapshot_json }{ snapshot_json }|.
        IF binding IS NOT INITIAL. sealed_text = |{ strlen( binding ) }:{ binding }{ sealed_text }|. ENDIF.
        cl_abap_message_digest=>calculate_hash_for_char( EXPORTING if_algorithm = 'SHA256' if_data = sealed_text
          IMPORTING ef_hashstring = seal-digest ).
        CHECK seal-digest IS NOT INITIAL.
        GET TIME STAMP FIELD seal-created_at.
        " 共享区只保存快照摘要，技能正文仍随调用方的私有 RFC 请求传递。
        EXPORT seal = seal TO SHARED BUFFER zllm_chat_hist(sk) FROM row ID key.
        valid = boolc( sy-subrc = 0 ).
      CATCH cx_root.
        CLEAR valid.
    ENDTRY.
  ENDMETHOD.

  METHOD consume_skill_snapshot.
    CHECK valid_request_id( request_id ) = abap_true AND skill_snapshot_json IS NOT INITIAL.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    DATA seal TYPE ty_skill_seal.
    DATA digest TYPE string.
    DATA row TYPE zllm_chat_hist.
    TRY.
        IMPORT seal = seal FROM SHARED BUFFER zllm_chat_hist(sk) TO row ID key.
        CHECK sy-subrc = 0 AND seal-digest IS NOT INITIAL AND seal-created_at IS NOT INITIAL.
        DATA now TYPE timestampl.
        GET TIME STAMP FIELD now.
        DATA(age) = cl_abap_tstmp=>subtract( tstmp1 = now tstmp2 = seal-created_at ).
        CHECK age BETWEEN 0 AND 600.
        DATA(sealed_text) = |{ strlen( skill_snapshot_json ) }:{ skill_snapshot_json }{ snapshot_json }|.
        IF binding IS NOT INITIAL. sealed_text = |{ strlen( binding ) }:{ binding }{ sealed_text }|. ENDIF.
        cl_abap_message_digest=>calculate_hash_for_char( EXPORTING if_algorithm = 'SHA256' if_data = sealed_text
          IMPORTING ef_hashstring = digest ).
        CHECK digest = seal-digest.
        DELETE FROM SHARED BUFFER zllm_chat_hist(sk) ID key.
        valid = boolc( sy-subrc = 0 ).
      CATCH cx_root.
        CLEAR valid.
    ENDTRY.
  ENDMETHOD.

  METHOD clear_skill_snapshot.
    CHECK valid_request_id( request_id ) = abap_true.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    TRY.
        DELETE FROM SHARED BUFFER zllm_chat_hist(sk) ID key.
      CATCH cx_root.
    ENDTRY.
  ENDMETHOD.

  METHOD lock_checkpoint.
    CHECK valid_request_id( request_id ) = abap_true.
    CALL FUNCTION 'ENQUEUE_EZLLM_CHAT_OWNER'
      EXPORTING mandt = sy-mandt relid = 'DP' owner = sy-uname conv_id = request_id _scope = '1'
      EXCEPTIONS foreign_lock = 1 system_failure = 2 OTHERS = 3.
    locked = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD unlock_checkpoint.
    CHECK valid_request_id( request_id ) = abap_true.
    CALL FUNCTION 'DEQUEUE_EZLLM_CHAT_OWNER'
      EXPORTING mandt = sy-mandt relid = 'DP' owner = sy-uname conv_id = request_id _scope = '1' _synchron = abap_true.
  ENDMETHOD.

  METHOD checkpoint_cutoff.
    DATA now TYPE timestampl.
    GET TIME STAMP FIELD now.
    cutoff = cl_abap_tstmp=>subtractsecs( tstmp = now secs = gc_checkpoint_ttl ).
  ENDMETHOD.

  METHOD has_deep_link.
    CHECK valid_request_id( conversation_id ) = abap_true.
    " 解码失败不能当作没有任务。分块残留同样阻止淘汰。
    DATA id TYPE sysuuid_c32.
    TRY.
        SELECT SINGLE conv_id FROM zllm_chat_hist INTO id
          WHERE relid = 'DX' AND owner = sy-uname AND conv_id = conversation_id.
        found = boolc( sy-subrc = 0 ).
      CATCH cx_sy_open_sql_db.
        found = abap_true.
    ENDTRY.
  ENDMETHOD.

  METHOD has_checkpoint_rows.
    CHECK valid_request_id( request_id ) = abap_true.
    DATA id TYPE sysuuid_c32.
    SELECT SINGLE conv_id FROM zllm_chat_hist INTO id
      WHERE relid IN ( 'DP', 'DM' ) AND owner = sy-uname AND conv_id = request_id.
    found = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD task_retained.
    " DX 按会话编号存储，标题才是任务编号。DP 与 DM 共用最后一次活动时间。
    DATA task_title TYPE zllm_chat_hist-title.
    DATA id TYPE sysuuid_c32.
    task_title = request_id.
    SELECT SINGLE conv_id FROM zllm_chat_hist INTO id
      WHERE owner = sy-uname AND relid = 'DX' AND title = task_title AND srtf2 = 0.
    IF sy-subrc = 0. keep = abap_true. RETURN. ENDIF.
    SELECT SINGLE conv_id FROM zllm_chat_hist INTO id
      WHERE owner = sy-uname AND relid IN ( 'DP', 'DM' ) AND conv_id = request_id AND updated_at >= cutoff.
    keep = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD sweep_checkpoints.
    " 在独立工作单元执行。每次最多检查 16 份，先按元数据筛选，再在锁内复核。
    DATA ids TYPE STANDARD TABLE OF sysuuid_c32 WITH EMPTY KEY.
    DATA scope TYPE RANGE OF sysuuid_c32.
    IF task_id IS SUPPLIED.
      CHECK valid_request_id( task_id ) = abap_true.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = task_id ) TO scope.
    ENDIF.
    DATA keys TYPE STANDARD TABLE OF zllm_chat_hist-title WITH EMPTY KEY.
    DATA cutoff TYPE timestampl.
    DATA row TYPE zllm_chat_hist.
    DATA format TYPE i.
    DATA key TYPE ty_key.
    key-owner = sy-uname.
    TRY.
        cutoff = checkpoint_cutoff( ).
        " 最多 20 个关联会话，加上本批候选和 1 条更多标记。
        SELECT conv_id FROM zllm_chat_hist INTO TABLE ids UP TO 37 ROWS
          WHERE relid = 'DP' AND owner = sy-uname AND srtf2 = 0 AND updated_at < cutoff AND conv_id IN scope
          ORDER BY updated_at conv_id.
      CATCH cx_root.
        stats-uncertain = 1. RETURN.
    ENDTRY.
    CHECK ids IS NOT INITIAL.
    " 与首次登记、归档、删除共用账号锁。任务使用非累积锁，不等待正在执行的后台。
    CALL FUNCTION 'ENQUEUE_EZLLM_CHAT_OWNER'
      EXPORTING mode_zllm_chat_hist = 'X' mandt = sy-mandt relid = 'CH' owner = sy-uname _scope = '1'
      EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0. stats-busy = 1. RETURN. ENDIF.
    TRY.
        " DX 没有首分块时无法可靠识别任务。关联异常或超过会话容量时保留所有候选。
        DATA link_count TYPE i.
        SELECT COUNT( DISTINCT conv_id ) FROM zllm_chat_hist INTO link_count WHERE relid = 'DX' AND owner = sy-uname.
        SELECT title FROM zllm_chat_hist INTO TABLE keys UP TO 21 ROWS
          WHERE relid = 'DX' AND owner = sy-uname AND srtf2 = 0.
        IF link_count <> lines( keys ) OR link_count > 20. stats-uncertain = 1. ENDIF.
        IF lines( ids ) > 36. stats-more = abap_true. ENDIF.
        LOOP AT keys INTO DATA(title).
          IF strlen( title ) <> 32 OR valid_request_id( CONV #( title ) ) <> abap_true.
            ADD 1 TO stats-uncertain. EXIT.
          ENDIF.
        ENDLOOP.
        IF stats-uncertain = 0.
          LOOP AT ids INTO DATA(id).
            IF line_exists( keys[ table_line = id ] ). ADD 1 TO stats-protected. CONTINUE. ENDIF.
            IF stats-examined >= gc_sweep_limit. stats-more = abap_true. EXIT. ENDIF.
            ADD 1 TO stats-examined.
            IF valid_request_id( id ) <> abap_true. ADD 1 TO stats-uncertain. CONTINUE. ENDIF.
            CALL FUNCTION 'ENQUEUE_EZLLM_CHAT_OWNER'
              EXPORTING mode_zllm_chat_hist = 'X' mandt = sy-mandt relid = 'DP' owner = sy-uname conv_id = id _scope = '1'
              EXCEPTIONS OTHERS = 1.
            IF sy-subrc <> 0. ADD 1 TO stats-busy. CONTINUE. ENDIF.
            TRY.
                CLEAR: format, row.
                key-conv_id = id.
                IMPORT format = format FROM DATABASE zllm_chat_hist(dp) TO row ID key.
                IF sy-subrc <> 0 OR format <> gc_checkpoint_format OR row-updated_at IS INITIAL.
                  ADD 1 TO stats-uncertain.
                ELSEIF task_retained( request_id = id cutoff = cutoff ) = abap_true.
                  ADD 1 TO stats-protected.
                ELSE.
                  ADD 1 TO stats-eligible.
                  IF apply = abap_true.
                    DELETE FROM DATABASE zllm_chat_hist(dp) ID key.
                    IF sy-subrc = 0.
                      DELETE FROM DATABASE zllm_chat_hist(dm) ID key.
                      COMMIT WORK AND WAIT.
                      ADD 1 TO stats-removed.
                    ELSE.
                      ROLLBACK WORK. ADD 1 TO stats-uncertain.
                    ENDIF.
                  ENDIF.
                ENDIF.
              CATCH cx_root.
                IF apply = abap_true. ROLLBACK WORK. ENDIF.
                ADD 1 TO stats-uncertain.
            ENDTRY.
            CALL FUNCTION 'DEQUEUE_EZLLM_CHAT_OWNER'
              EXPORTING mode_zllm_chat_hist = 'X' mandt = sy-mandt relid = 'DP' owner = sy-uname conv_id = id
                        _scope = '1' _synchron = abap_true.
          ENDLOOP.
        ENDIF.
      CATCH cx_root.
        ADD 1 TO stats-uncertain.
    ENDTRY.
    CALL FUNCTION 'DEQUEUE_EZLLM_CHAT_OWNER'
      EXPORTING mode_zllm_chat_hist = 'X' mandt = sy-mandt relid = 'CH' owner = sy-uname _scope = '1' _synchron = abap_true.
  ENDMETHOD.

  METHOD save_checkpoint.
    CHECK valid_request_id( request_id ) = abap_true AND payload IS NOT INITIAL AND xstrlen( payload ) <= gc_checkpoint_size.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    DATA row TYPE zllm_chat_hist.
    GET TIME STAMP FIELD row-updated_at.
    TRY.
        EXPORT format = gc_checkpoint_format checkpoint = payload TO DATABASE zllm_chat_hist(dp) FROM row ID key COMPRESSION ON.
        saved = boolc( sy-subrc = 0 ).
        IF saved = abap_true. COMMIT WORK AND WAIT. ELSE. ROLLBACK WORK. ENDIF.
      CATCH cx_root.
        ROLLBACK WORK.
        CLEAR saved.
    ENDTRY.
  ENDMETHOD.

  METHOD load_checkpoint.
    CHECK valid_request_id( request_id ) = abap_true.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    DATA row TYPE zllm_chat_hist.
    DATA format TYPE i.
    TRY.
        IMPORT format = format checkpoint = payload FROM DATABASE zllm_chat_hist(dp) TO row ID key.
        IF sy-subrc <> 0 OR format <> gc_checkpoint_format OR xstrlen( payload ) > gc_checkpoint_size.
          CLEAR payload. RETURN.
        ENDIF.
        DATA(cutoff) = checkpoint_cutoff( ).
        IF row-updated_at < cutoff AND task_retained( request_id = request_id cutoff = cutoff ) = abap_false.
          CLEAR payload.
        ENDIF.
      CATCH cx_root.
        CLEAR payload.
    ENDTRY.
  ENDMETHOD.

  METHOD latest_checkpoint.
    " 已绑定任务统一在原会话恢复。直接续查只列未绑定且最近仍有活动的检查点。
    DATA ids TYPE STANDARD TABLE OF sysuuid_c32 WITH EMPTY KEY.
    TRY.
        DATA(cutoff) = checkpoint_cutoff( ).
        SELECT conv_id FROM zllm_chat_hist INTO TABLE ids UP TO 42 ROWS
          WHERE relid IN ( 'DP', 'DM' ) AND owner = sy-uname AND srtf2 = 0 AND updated_at >= cutoff
          ORDER BY updated_at DESCENDING conv_id.
        LOOP AT ids INTO DATA(id).
          IF linked_conversation( id ) IS NOT INITIAL. CONTINUE. ENDIF.
          SELECT SINGLE conv_id FROM zllm_chat_hist INTO request_id
            WHERE relid = 'DP' AND owner = sy-uname AND conv_id = id AND srtf2 = 0.
          IF sy-subrc = 0. EXIT. ENDIF.
        ENDLOOP.
      CATCH cx_root.
        CLEAR request_id.
    ENDTRY.
  ENDMETHOD.

  METHOD clear_checkpoint.
    CHECK valid_request_id( request_id ) = abap_true.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    TRY.
        DELETE FROM DATABASE zllm_chat_hist(dp) ID key.
        DELETE FROM DATABASE zllm_chat_hist(dm) ID key.
        COMMIT WORK AND WAIT.
      CATCH cx_root.
        ROLLBACK WORK.
    ENDTRY.
  ENDMETHOD.

  METHOD save_deep_step.
    CHECK valid_request_id( request_id ) = abap_true AND strlen( step-id ) = 64.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    DATA row TYPE zllm_chat_hist.
    GET TIME STAMP FIELD row-updated_at.
    TRY.
        EXPORT model_step = step TO DATABASE zllm_chat_hist(dm) FROM row ID key.
        saved = boolc( sy-subrc = 0 ).
        IF saved = abap_true. COMMIT WORK AND WAIT. ELSE. ROLLBACK WORK. ENDIF.
      CATCH cx_root.
        ROLLBACK WORK.
        CLEAR saved.
    ENDTRY.
  ENDMETHOD.

  METHOD load_deep_step.
    CHECK valid_request_id( request_id ) = abap_true.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = request_id ).
    DATA row TYPE zllm_chat_hist.
    TRY.
        IMPORT model_step = step FROM DATABASE zllm_chat_hist(dm) TO row ID key.
        IF sy-subrc <> 0. CLEAR step. RETURN. ENDIF.
        DATA(cutoff) = checkpoint_cutoff( ).
        IF row-updated_at < cutoff AND task_retained( request_id = request_id cutoff = cutoff ) = abap_false.
          CLEAR step.
        ENDIF.
      CATCH cx_root.
        CLEAR step.
    ENDTRY.
  ENDMETHOD.

  METHOD deep_binding.
    IF request-conversation_id IS NOT INITIAL.
      binding = |{ request-conversation_id }/{ request-resume_of_request }/{ request-finish_from_checkpoint }|.
    ENDIF.
  ENDMETHOD.

  METHOD lock_deep_link.
    CHECK valid_request_id( conversation_id ) = abap_true.
    CALL FUNCTION 'ENQUEUE_EZLLM_CHAT_OWNER'
      EXPORTING mandt = sy-mandt relid = 'DX' owner = sy-uname conv_id = conversation_id _scope = '1'
      EXCEPTIONS foreign_lock = 1 system_failure = 2 OTHERS = 3.
    locked = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD unlock_deep_link.
    CHECK valid_request_id( conversation_id ) = abap_true.
    CALL FUNCTION 'DEQUEUE_EZLLM_CHAT_OWNER'
      EXPORTING mandt = sy-mandt relid = 'DX' owner = sy-uname conv_id = conversation_id _scope = '1' _synchron = abap_true.
  ENDMETHOD.

  METHOD read_deep_link.
    CHECK valid_request_id( conversation_id ) = abap_true.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = conversation_id ).
    TRY.
        IMPORT link = link FROM DATABASE zllm_chat_hist(dx) ID key.
        IF sy-subrc <> 0 OR valid_request_id( link-task_id ) = abap_false. CLEAR link. ENDIF.
      CATCH cx_root.
        CLEAR link.
    ENDTRY.
  ENDMETHOD.

  METHOD write_deep_link.
    CHECK valid_request_id( conversation_id ) = abap_true AND valid_request_id( link-task_id ) = abap_true.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = conversation_id ).
    DATA(row) = VALUE zllm_chat_hist( title = link-task_id revision = link-revision ).
    DATA(entry) = link.
    GET TIME STAMP FIELD entry-updated_at.
    row-updated_at = entry-updated_at.
    EXPORT link = entry TO DATABASE zllm_chat_hist(dx) FROM row ID key COMPRESSION ON.
    saved = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD delete_deep_link.
    CHECK valid_request_id( conversation_id ) = abap_true.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = conversation_id ).
    DELETE FROM DATABASE zllm_chat_hist(dx) ID key.
  ENDMETHOD.

  METHOD linked_conversation.
    CHECK valid_request_id( task_id ) = abap_true.
    DATA(task_title) = CONV zllm_chat_hist-title( task_id ).
    TRY.
        SELECT SINGLE conv_id FROM zllm_chat_hist INTO conversation_id
          WHERE relid = 'DX' AND owner = sy-uname AND title = task_title AND srtf2 = 0.
      CATCH cx_sy_open_sql_db.
        CLEAR conversation_id.
    ENDTRY.
  ENDMETHOD.

  METHOD queued_deep_link.
    CHECK link-state = 'Q' AND link-updated_at IS NOT INITIAL.
    DATA now TYPE timestampl.
    GET TIME STAMP FIELD now.
    queued = boolc( cl_abap_tstmp=>subtract( tstmp1 = now tstmp2 = link-updated_at ) < gc_queued_seconds ).
  ENDMETHOD.

  METHOD set_worker_context.
    gv_worker_context = abap_true.
  ENDMETHOD.

  METHOD effective_tcode.
    result = sy-tcode.
    IF gv_worker_context = abap_true. result = 'ZAI'. ENDIF.
  ENDMETHOD.
ENDCLASS.

