FUNCTION-POOL zai_chat_async.

INCLUDE zllm_chat_session.
INCLUDE zllm_chat_store.

CLASS lcl_chat_worker DEFINITION FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CLASS-METHODS dispatch IMPORTING action TYPE char10 request_id TYPE sysuuid_c32 payload TYPE xstring image TYPE xstring
                           EXPORTING result TYPE xstring error TYPE string.
    CLASS-METHODS on_progress FOR EVENT progress OF lcl_chat_session IMPORTING iv_text.

  PRIVATE SECTION.
    CONSTANTS gc_continue TYPE string VALUE '解除本题 Token 上限并继续'.
    CONSTANTS gc_finish TYPE string VALUE '按已有证据作答'.
    CLASS-DATA go_session TYPE REF TO lcl_chat_session.
    CLASS-DATA gv_client TYPE mandt.
    CLASS-DATA gv_owner TYPE syuname.
    CLASS-DATA gv_request TYPE sysuuid_c32.
    CLASS-DATA gv_progress_id TYPE sysuuid_c32.
    CLASS-DATA gv_paused_request TYPE sysuuid_c32.

    CLASS-METHODS answer IMPORTING request TYPE zcl_ai_chat_async_pipe=>ty_request
      image TYPE xstring action TYPE char10
      RETURNING VALUE(result) TYPE zcl_ai_chat_async_pipe=>ty_result.
    CLASS-METHODS dispatch_linked IMPORTING action TYPE char10 request_id TYPE sysuuid_c32
      request TYPE zcl_ai_chat_async_pipe=>ty_request image TYPE xstring
      EXPORTING result TYPE xstring error TYPE string.
ENDCLASS.

CLASS lcl_chat_worker IMPLEMENTATION.
  METHOD dispatch.
    CLEAR: result, error.
    IF ( action <> 'TURN' AND action <> 'RESUME' AND action <> 'RECOVER' AND action <> 'CLOSE' )
      OR zcl_ai_chat_async_pipe=>valid_request_id( request_id ) = abap_false.
      error = '异步请求参数无效。'. RETURN.
    ENDIF.
    IF go_session IS BOUND AND ( gv_owner <> sy-uname OR gv_client <> sy-mandt ).
      error = '异步会话身份已变化，请重新打开会话。'. RETURN.
    ENDIF.
    IF action = 'CLOSE'.
      IF go_session IS BOUND.
        SET HANDLER lcl_chat_worker=>on_progress FOR go_session ACTIVATION abap_false.
      ENDIF.
      CLEAR: go_session, gv_client, gv_owner, gv_request, gv_paused_request, gv_progress_id.
      RETURN.
    ENDIF.
    AUTHORITY-CHECK OBJECT 'S_TCODE' ID 'TCD' FIELD 'ZAI'.
    IF sy-subrc <> 0.
      error = '当前用户没有启动 SAP AI 助手的权限。'. RETURN.
    ENDIF.
    CALL FUNCTION 'AUTHORITY_CHECK_TCODE' EXPORTING tcode = 'ZAI' EXCEPTIONS ok = 0 not_ok = 1 OTHERS = 2.
    IF sy-subrc <> 0.
      error = 'SAP AI 助手的启动权限检查未通过。'. RETURN.
    ENDIF.
    IF payload IS INITIAL OR xstrlen( image ) > lcl_chat_vision=>gc_max_packet_bytes.
      error = '异步问题参数缺失或图片超出大小限制。'. RETURN.
    ENDIF.

    TRY.
        DATA request TYPE zcl_ai_chat_async_pipe=>ty_request.
        zcl_ai_chat_async_pipe=>decode_request( EXPORTING payload = payload
          IMPORTING binding = DATA(binding) RECEIVING request = request ).
      CATCH cx_root.
        error = '无法读取异步问题参数。'. RETURN.
    ENDTRY.
    IF action = 'RESUME'.
      IF go_session IS NOT BOUND OR gv_paused_request IS INITIAL
        OR request-resume_of_request <> gv_paused_request.
        error = '后台查证已失效，请重新提交问题。'. RETURN.
      ENDIF.
      DATA(command) = condense( request-prompt ).
      IF ( command <> gc_continue AND command <> gc_finish )
        OR request-snapshot_json IS NOT INITIAL
        OR request-skill_snapshot_json IS NOT INITIAL
        OR request-selected_skills IS NOT INITIAL
        OR request-image_mime IS NOT INITIAL
        OR request-image_context IS NOT INITIAL OR image IS NOT INITIAL.
        error = '后台续跑参数无效。'. RETURN.
      ENDIF.
    ELSEIF action = 'RECOVER'.
      IF go_session IS BOUND OR request-resume_of_request = request_id
        OR zcl_ai_chat_async_pipe=>valid_request_id( request-resume_of_request ) = abap_false
        OR request-image_mime IS NOT INITIAL OR request-image_context IS NOT INITIAL OR image IS NOT INITIAL.
        error = '自动恢复参数无效。'. RETURN.
      ENDIF.
    ELSEIF gv_paused_request IS NOT INITIAL
      OR request-resume_of_request IS NOT INITIAL.
      error = '后台请求与当前查证状态不一致。'. RETURN.
    ENDIF.
    IF action <> 'RESUME' AND zcl_ai_chat_async_pipe=>consume_skill_snapshot( request_id = request_id
        skill_snapshot_json = request-skill_snapshot_json snapshot_json = request-snapshot_json
        binding = binding ) = abap_false.
      error = '本题技能或历史快照已失效，请重新发起问题。'. RETURN.
    ENDIF.
    zcl_ai_chat_async_pipe=>set_worker_context( ).
    IF request-conversation_id IS NOT INITIAL.
      dispatch_linked( EXPORTING action = action request_id = request_id request = request image = image
        IMPORTING result = result error = error ).
      RETURN.
    ENDIF.
    gv_request = request_id.
    CASE action.
      WHEN 'TURN'.
        gv_progress_id = request_id.
        DATA(progress_command) = condense( request-prompt ).
        FIND REGEX '^/续查 ([0-9A-Fa-f]{32})$' IN progress_command SUBMATCHES DATA(deep_id).
        IF sy-subrc = 0 AND image IS INITIAL AND request-image_context IS INITIAL.
          gv_progress_id = to_upper( deep_id ).
        ENDIF.
      WHEN 'RECOVER'. gv_progress_id = request-resume_of_request.
    ENDCASE.
    CLEAR gv_paused_request.
    TRY.
        DATA(response) = answer( request = request image = image action = action ).
        response-request_id = request_id.
        result = zcl_ai_chat_async_pipe=>encode_result( response ).
        IF response-paused = abap_true. gv_paused_request = request_id. ENDIF.
      CATCH cx_root.
        error = '异步请求处理失败，请重试。'.
    ENDTRY.
    CLEAR gv_request.
  ENDMETHOD.

  METHOD dispatch_linked.
    DATA(conversation) = request-conversation_id.
    DATA(root) = COND sysuuid_c32( WHEN action = 'RECOVER' THEN request-resume_of_request ELSE request_id ).
    IF go_session IS BOUND OR ( action <> 'TURN' AND action <> 'RECOVER' )
      OR zcl_ai_chat_async_pipe=>lock_deep_link( conversation ) = abap_false.
      error = '会话查证已在处理，请等待原任务。'. RETURN.
    ENDIF.
    TRY.
        DATA(link) = zcl_ai_chat_async_pipe=>read_deep_link( conversation ).
        DATA revision TYPE i.
        SELECT SINGLE revision FROM zllm_chat_hist INTO revision
          WHERE relid = 'CH' AND owner = sy-uname AND conv_id = conversation AND srtf2 = 0.
        IF link-task_id <> root OR link-prompt <> request-prompt OR revision <= 0 OR link-revision <> revision.
          error = '查证与原会话不匹配。'.
        ELSEIF link-state = 'D'.
          link-reply-request_id = request_id.
          result = zcl_ai_chat_async_pipe=>encode_result( link-reply ).
        ELSEIF ( action = 'TURN' AND ( link-state <> 'Q' OR request-prompt NP '/深度查证 *' ) )
          OR ( action = 'RECOVER' AND zcl_ai_chat_async_pipe=>load_checkpoint( root ) IS INITIAL ).
          error = '该任务不能重新启动，请从会话查看可用状态。'.
        ELSE.
          link-state = 'R'.
          IF zcl_ai_chat_async_pipe=>write_deep_link( conversation_id = conversation link = link ) = abap_true.
            COMMIT WORK AND WAIT.
            gv_request = request_id. gv_progress_id = root.
            DATA(reply) = answer( request = request image = image action = action ).
            reply-request_id = request_id.
            link-progress = zcl_ai_chat_async_pipe=>read_progress( root ).
            link-reply = reply.
            " 持久结果沿用会话归档的数据范围，不保存原始工具明细或图片。
            CLEAR: link-reply-messages, link-reply-image_context.
            link-state = COND #( WHEN reply-error IS NOT INITIAL THEN 'E'
              WHEN reply-paused = abap_true OR reply-deep_recoverable = abap_true OR reply-deep_checkpoint = abap_true THEN 'P'
              ELSE 'D' ).
            IF link-state = 'D' AND reply-snapshot_json IS NOT INITIAL.
              DATA snapshot TYPE lcl_chat_session=>ty_snapshot.
              zcl_llm_common=>from_json( EXPORTING json = reply-snapshot_json CHANGING data = snapshot ).
              " 与完成态一道提交。即使关闭页面，下载文件也不再依赖临时产物的保留时间。
              error = lcl_chat_store=>write_files( is_snapshot = snapshot iv_id = conversation ).
            ENDIF.
            IF error IS INITIAL AND zcl_ai_chat_async_pipe=>write_deep_link( conversation_id = conversation link = link ) = abap_true.
              COMMIT WORK AND WAIT.
              IF link-state = 'D'. zcl_ai_chat_async_pipe=>clear_checkpoint( root ). ENDIF.
              result = zcl_ai_chat_async_pipe=>encode_result( reply ).
            ELSE.
              ROLLBACK WORK.
              IF error IS INITIAL. error = '无法保存查证结果，可在原会话从检查点继续。'. ENDIF.
            ENDIF.
          ELSE.
            ROLLBACK WORK.
            error = '无法更新任务状态。'.
          ENDIF.
        ENDIF.
      CATCH cx_root.
        ROLLBACK WORK.
        error = '查证意外中断，可在原会话查看检查点。'.
    ENDTRY.
    IF go_session IS BOUND.
      SET HANDLER lcl_chat_worker=>on_progress FOR go_session ACTIVATION abap_false.
    ENDIF.
    CLEAR: go_session, gv_client, gv_owner, gv_request, gv_paused_request, gv_progress_id.
    zcl_ai_chat_async_pipe=>unlock_deep_link( conversation ).
  ENDMETHOD.

  METHOD answer.
    result-image_context = request-image_context.
    DATA(prompt) = request-prompt.
    DATA frozen TYPE lcl_chat_session=>ty_turn_skills.
    IF action <> 'RESUME'.
      zcl_llm_common=>from_json( EXPORTING json = request-skill_snapshot_json CHANGING data = frozen ).
    ENDIF.

    IF go_session IS NOT BOUND.
      DATA previous TYPE lcl_chat_session=>ty_snapshot.
      IF request-snapshot_json IS NOT INITIAL.
        zcl_llm_common=>from_json( EXPORTING json = request-snapshot_json CHANGING data = previous ).
      ENDIF.
      DATA(session) = NEW lcl_chat_session( ).
      result-error = session->initialize( is_transcript = previous ).
      IF result-error IS NOT INITIAL. RETURN. ENDIF.
      session->bind_deep_session( request-conversation_id ).
      go_session = session.
      gv_client = sy-mandt.
      gv_owner = sy-uname.
      SET HANDLER lcl_chat_worker=>on_progress FOR go_session.
    ENDIF.

    IF action <> 'RESUME'.
      result-error = go_session->set_selected_skills( request-selected_skills ).
    ENDIF.
    IF result-error IS INITIAL AND image IS NOT INITIAL.
      FIND REGEX '[^[:space:]]' IN prompt.
      IF sy-subrc <> 0.
        prompt = '请概述各附件中能确认的内容，并指出待核实之处。'.
      ENDIF.
      zcl_ai_chat_async_pipe=>publish_progress( request_id = gv_progress_id phase = 'IMAGE' ).
      DATA observation TYPE string.
      IF request-image_mime = lcl_chat_vision=>gc_batch_mime.
        lcl_chat_vision=>recognize_files( EXPORTING packet = image question = prompt
          IMPORTING observation = observation error = result-error ).
      ELSE.
        go_session->recognize_image( EXPORTING iv_image = image iv_mime = request-image_mime iv_question = prompt
          IMPORTING ev_observation = observation ev_error = result-error ).
      ENDIF.
      IF result-error IS INITIAL AND observation IS INITIAL.
        result-error = '附件处理未返回可用内容，请重试。'.
      ELSEIF result-error IS INITIAL.
        result-image_context = observation.
        result-image_consumed = abap_true.
      ENDIF.
    ENDIF.

    IF result-error IS INITIAL.
      IF action = 'RECOVER'.
        result-error = go_session->reconnect_deep( iv_id = request-resume_of_request iv_prompt = prompt
          iv_finish = request-finish_from_checkpoint ).
      ELSEIF action = 'RESUME'.
        result-error = go_session->send( iv_prompt = prompt iv_request_id = gv_request ).
      ELSE.
        IF gv_progress_id = gv_request.
          zcl_ai_chat_async_pipe=>publish_progress( request_id = gv_progress_id phase = 'PREPARE' ).
        ENDIF.
        result-error = go_session->send( iv_prompt = prompt iv_request_id = gv_request
          iv_image_context = result-image_context it_frozen_skills = frozen ).
      ENDIF.
      result-skill_notice = go_session->get_skill_notice( ).
    ENDIF.
    DATA(snapshot) = go_session->get_transcript( ).
    DATA(metrics) = go_session->get_metrics( ).
    result-paused = boolc( result-error IS INITIAL AND snapshot-interrupted = abap_true AND metrics-stop_reason = 'TOKEN_BUDGET' ).
    result-deep_recoverable = boolc( result-error IS INITIAL AND metrics-stop_reason = 'DEEP_RECONNECT' ).
    result-deep_checkpoint = boolc( metrics-stop_reason = 'DEEP_PAUSED' ).
    result-snapshot_json = zcl_llm_common=>to_json( data = snapshot compress = abap_false ).
    result-registered_tools = go_session->registered_tools.
    result-messages = zcl_ai_chat_async_pipe=>wire_messages( go_session->get_messages( ) ).
  ENDMETHOD.

  METHOD on_progress.
    " 共享缓冲只保存固定阶段和时间，正文、参数、回执仍通过专属 RFC 会话传递。
    IF iv_text CP 'ZAI_TOOL|*'.
      FIND REGEX '^ZAI_TOOL[|]([0-9]{1,3})[|]([A-Z0-9_]{1,40})$' IN iv_text
        SUBMATCHES DATA(round_text) DATA(tool_name).
      IF sy-subrc = 0.
        zcl_ai_chat_async_pipe=>publish_progress( request_id = gv_progress_id phase = 'TOOLS'
          round_number = CONV i( round_text ) tool_name = tool_name ).
      ENDIF.
      RETURN.
    ENDIF.
    DATA(phase) = SWITCH string( iv_text
      WHEN '正在查询授权的 SAP 表数据……' OR 'AI 正在读取 SAP 数据……' THEN 'TOOLS'
      WHEN '正在根据活动源码回答……' THEN 'SUMMARY'
      WHEN 'ZAI_MODEL' THEN 'MODEL' ).
    IF phase IS NOT INITIAL.
      zcl_ai_chat_async_pipe=>publish_progress( request_id = gv_progress_id phase = phase ).
    ENDIF.
  ENDMETHOD.
ENDCLASS.
