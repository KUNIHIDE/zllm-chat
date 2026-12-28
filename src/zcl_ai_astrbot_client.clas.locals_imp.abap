CLASS lcl_astrbot_http IMPLEMENTATION.
  METHOD constructor.
    mv_destination = destination.
  ENDMETHOD.

  METHOD zif_llm_http_client_wrapper~get_client.
    CREATE OBJECT client TYPE lcl_astrbot_http EXPORTING destination = provider_config-rfc_destination.
  ENDMETHOD.

  METHOD zif_llm_http_client_wrapper~set_header.
    " 由 HTTP 适配器设置固定请求头。
  ENDMETHOD.

  METHOD zif_llm_http_client_wrapper~set_url.
    mv_path = url.
  ENDMETHOD.

  METHOD zif_llm_http_client_wrapper~communicate.
    DATA(task) = zcl_ai_astrbot_client=>get_deep_task( ).
    IF task-id IS NOT INITIAL AND mv_path = gc_model_path.
      response = deep_step( request = request id = task-id rounds = task-rounds
        calls = task-calls resume = task-resume ).
      IF response-code = 200.
        zcl_ai_astrbot_client=>record_deep_end( id = task-id json = response-response ).
      ENDIF.
    ELSE.
      response = post( path = mv_path body = request ).
    ENDIF.
  ENDMETHOD.

  METHOD cancel_task.
    DATA: BEGIN OF command, action TYPE string, task_id TYPE sysuuid_c32, owner TYPE string, END OF command.
    command-action = 'cancel'. command-task_id = id. command-owner = |{ sy-sysid }/{ sy-mandt }/{ sy-uname }|.
    DATA(reply) = post( path = gc_task_path body = zcl_llm_common=>to_json( data = command compress = abap_false ) timeout = 6 ).
    DATA: BEGIN OF result, state TYPE string, END OF result.
    IF reply-code = 200.
      TRY.
          zcl_llm_common=>from_json( EXPORTING json = reply-response CHANGING data = result ).
          canceled = boolc( result-state = 'CANCELED' ).
        CATCH cx_root.
      ENDTRY.
    ENDIF.
  ENDMETHOD.

  METHOD recover_task.
    CLEAR: answer, reason.
    DATA: BEGIN OF command, action TYPE string, task_id TYPE sysuuid_c32, owner TYPE string, END OF command.
    command-action = 'recover'. command-task_id = id. command-owner = |{ sy-sysid }/{ sy-mandt }/{ sy-uname }|.
    DATA(reply) = post( path = gc_task_path body = zcl_llm_common=>to_json( data = command compress = abap_false ) timeout = 6 ).
    CHECK reply-code = 200.
    TYPES: BEGIN OF ty_message, role TYPE string, content TYPE string, END OF ty_message,
           BEGIN OF ty_choice, message TYPE ty_message, END OF ty_choice.
    DATA: BEGIN OF received, choices TYPE STANDARD TABLE OF ty_choice WITH EMPTY KEY, zai_state TYPE string, zai_reason TYPE string, END OF received.
    TRY.
        zcl_llm_common=>from_json( EXPORTING json = reply-response CHANGING data = received ).
        CHECK lines( received-choices ) = 1 AND received-choices[ 1 ]-message-role = 'assistant'.
        answer = received-choices[ 1 ]-message-content.
        IF received-zai_state = 'PARTIAL' AND received-zai_reason = zcl_ai_astrbot_client=>output_limit.
          " 即使没有正文也能取回终止状态。提示由调用方结合本地证据生成。
          reason = received-zai_reason.
        ELSEIF received-zai_state = 'PARTIAL'.
          answer = '远端已提前停止，以下仅为部分结论。' && cl_abap_char_utilities=>newline && answer.
        ENDIF.
      CATCH cx_root.
    ENDTRY.
  ENDMETHOD.

  METHOD deep_step.
    DATA: BEGIN OF command,
            action TYPE string, task_id TYPE sysuuid_c32, owner TYPE string, step_id TYPE string,
            rounds TYPE i, calls TYPE i,
          END OF command.
    DATA digest TYPE string.
    TRY.
        cl_abap_message_digest=>calculate_hash_for_char( EXPORTING if_algorithm = 'SHA256' if_data = request
          IMPORTING ef_hashstring = digest ).
      CATCH cx_abap_message_digest.
        response-code = 500. response-message = '无法创建深度查证请求标识。'. RETURN.
    ENDTRY.
    command-task_id = id. command-owner = |{ sy-sysid }/{ sy-mandt }/{ sy-uname }|.
    digest = to_lower( digest ).
    command-step_id = digest. command-rounds = rounds. command-calls = calls.
    DATA(task) = zcl_ai_astrbot_client=>get_deep_task( ).
    DATA body TYPE string.
    DATA(submit) = CONV abap_bool( boolc( resume <> abap_true ) ).
    DATA resume_step TYPE abap_bool.
    IF resume = abap_true.
      DATA(previous) = zcl_ai_chat_async_pipe=>load_deep_step( id ).
      IF previous-id IS INITIAL.
        " 旧检查点仅按重建摘要查询。未找到也无法证明此前没有提交过。
        command-step_id = digest.
      ELSEIF previous-rounds = rounds AND previous-calls = calls.
        command-step_id = previous-id.
      ELSEIF previous-rounds <= rounds AND previous-calls <= calls AND previous-id <> digest.
        " SAP 已推进到下一步，前一条模型回执不再适用。
        submit = abap_true.
      ELSE.
        response-code = 409. response-message = '模型步骤与检查点计数不一致。'. RETURN.
      ENDIF.
    ENDIF.
    command-action = 'sync'.
    DATA(sync_body) = zcl_llm_common=>to_json( data = command compress = abap_false ).
    DATA next_progress TYPE i VALUE 94000.
    DATA now TYPE timestampl.
    DATA waiting TYPE abap_bool.
    DATA: BEGIN OF status, state TYPE string, END OF status.
    DO.
      GET TIME STAMP FIELD now.
      DATA(seconds) = cl_abap_tstmp=>subtract( tstmp1 = now tstmp2 = task-started_at ).
      DATA(elapsed) = CONV i( seconds * 1000 ).
      DATA(left_sec) = ( task-remaining_ms - elapsed ) DIV 1000.
      IF left_sec <= 0.
        response-code = 408. response-message = '本题剩余等待时间不足。'.
        CLEAR response-response. RETURN.
      ENDIF.
      DATA(wait_sec) = nmin( val1 = 6 val2 = left_sec ).
      IF submit = abap_true.
        IF zcl_ai_chat_async_pipe=>save_deep_step(
          request_id = id step = VALUE #( id = digest rounds = rounds calls = calls ) ) = abap_false.
          response-code = 500. response-message = '无法保存深度查证模型步骤。'. RETURN.
        ENDIF.
        command-action = 'submit'.
        body = zcl_llm_common=>to_json( data = command compress = abap_false ).
        DATA(last) = strlen( body ) - 1.
        body = body(last) && ',"separate_queue":true,"request":' && request && '}'.
        response = post( path = gc_task_path body = body timeout = wait_sec ).
        CLEAR submit.
      ELSEIF resume_step = abap_true.
        command-action = 'resume'.
        body = zcl_llm_common=>to_json( data = command compress = abap_false ).
        response = post( path = gc_task_path body = body timeout = wait_sec ).
        CLEAR resume_step.
      ELSE.
        response = post( path = gc_task_path body = sync_body timeout = wait_sec ).
        " 接回时只有插件明确报告上次推理失败才能重试。同一步的在途、未知或 404 均不得重提。
        IF resume = abap_true AND waiting = abap_false AND response-code = 504
           AND ( response-message = 'MODEL_TIMEOUT' OR response-message = 'MODEL_UNAVAILABLE' OR response-message = 'QUEUE_TIMEOUT' ).
          " 先重算剩余时间，避免把同步查询前的等待额度再用一次。
          resume_step = abap_true. CONTINUE.
        ENDIF.
      ENDIF.
      IF response-code <> 202. RETURN. ENDIF.
      CLEAR status.
      TRY.
          zcl_llm_common=>from_json( EXPORTING json = response-response CHANGING data = status ).
        CATCH cx_root.
          CLEAR status.
      ENDTRY.
      IF status-state <> 'RUNNING'.
        response-code = 502. response-message = '无法确认模型步骤的运行状态。'.
        CLEAR response-response. RETURN.
      ENDIF.
      waiting = abap_true.
      " 94 秒只调整轮询间隔并刷新进度。继续使用同一请求、步骤与本题剩余时间。
      IF elapsed >= next_progress.
        zcl_ai_chat_async_pipe=>publish_progress( request_id = id phase = 'MODEL' ).
        next_progress = elapsed + 94000.
      ENDIF.
      IF elapsed >= 94000. WAIT UP TO 1 SECONDS.
      ELSE. WAIT UP TO '0.4' SECONDS. ENDIF.
    ENDDO.
  ENDMETHOD.

  METHOD post.
    DATA http TYPE REF TO if_http_client.
    response-code = 503.
    response-message = 'AstrBot 目的地不可用。'.
    cl_http_client=>create_by_destination( EXPORTING destination = mv_destination
      IMPORTING client = http EXCEPTIONS OTHERS = 1 ).
    IF sy-subrc <> 0 OR http IS NOT BOUND. RETURN. ENDIF.

    TRY.
        http->propertytype_redirect = if_http_client=>co_disabled.
        http->propertytype_logon_popup = if_http_client=>co_disabled.
        http->propertytype_accept_cookie = if_http_client=>co_disabled.
        http->request->set_version( if_http_request=>co_protocol_version_1_1 ).
        http->request->set_method( if_http_request=>co_request_method_post ).
        cl_http_utility=>set_request_uri( request = http->request uri = path ).
        http->request->set_content_type( 'application/json; charset=utf-8' ).
        http->request->set_header_field( name = 'Accept' value = 'application/json' ).
        http->request->set_data( cl_abap_codepage=>convert_to( body ) ).
        http->send( EXPORTING timeout = timeout EXCEPTIONS OTHERS = 1 ).
        IF sy-subrc = 0. http->receive( EXCEPTIONS OTHERS = 1 ). ENDIF.
        IF sy-subrc <> 0.
          response-code = 504.
          response-message = 'AstrBot 通信失败或等待超时。'.
        ELSE.
          http->response->get_status( IMPORTING code = response-code ).
          IF response-code = 200 OR ( path = gc_task_path AND response-code = 202 ).
            DATA(bytes) = http->response->get_data( ).
            IF xstrlen( bytes ) <= 1048576 AND http->response->get_content_type( ) CS 'application/json'.
              response-response = cl_abap_codepage=>convert_from( bytes ).
              CLEAR response-message.
            ELSE.
              response-code = 502.
              response-message = 'AstrBot 回执格式无效或体积超限。'.
            ENDIF.
          ELSE.
            response-message = |AstrBot 请求失败（HTTP { response-code }）。|.
            IF response-code < 400. response-code = 502. ENDIF.
            IF ( path = gc_task_path AND response-code = 504 ) OR ( path = gc_model_path AND response-code = 502 ).
              " 只读取已知错误码。网关超时、断线和非 JSON 回执均不能证明推理已失败。
              bytes = http->response->get_data( ).
              IF xstrlen( bytes ) <= 4096 AND http->response->get_content_type( ) CS 'application/json'.
                DATA: BEGIN OF issue, BEGIN OF error, code TYPE string, END OF error, END OF issue.
                TRY.
                    zcl_llm_common=>from_json( EXPORTING json = cl_abap_codepage=>convert_from( bytes )
                      CHANGING data = issue ).
                    IF issue-error-code = 'MODEL_UNAVAILABLE' OR ( path = gc_task_path AND
                       ( issue-error-code = 'MODEL_TIMEOUT' OR issue-error-code = 'QUEUE_TIMEOUT' ) ).
                      response-message = issue-error-code.
                    ENDIF.
                  CATCH cx_root.
                ENDTRY.
              ENDIF.
            ENDIF.
          ENDIF.
        ENDIF.
      CATCH cx_root.
        response-code = 502.
        response-message = '无法读取 AstrBot 回执。'.
        CLEAR response-response.
    ENDTRY.
    http->close( EXCEPTIONS OTHERS = 1 ).
  ENDMETHOD.

  METHOD zif_llm_http_client_wrapper~close_client.
    " HTTP 连接在单次请求内关闭。
  ENDMETHOD.

  METHOD zif_llm_http_client_wrapper~set_parmeter.
    " 本入口只发送 JSON 请求体。
  ENDMETHOD.

  METHOD zif_llm_http_client_wrapper~get_req_headers.
  ENDMETHOD.
ENDCLASS.
