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
    DATA: BEGIN OF command, action TYPE string, task_id TYPE sysuuid_c32, owner TYPE string, END OF command.
    command-action = 'recover'. command-task_id = id. command-owner = |{ sy-sysid }/{ sy-mandt }/{ sy-uname }|.
    DATA(reply) = post( path = gc_task_path body = zcl_llm_common=>to_json( data = command compress = abap_false ) timeout = 6 ).
    CHECK reply-code = 200.
    TYPES: BEGIN OF ty_message, role TYPE string, content TYPE string, END OF ty_message,
           BEGIN OF ty_choice, message TYPE ty_message, END OF ty_choice.
    DATA: BEGIN OF received, choices TYPE STANDARD TABLE OF ty_choice WITH EMPTY KEY, END OF received.
    TRY.
        zcl_llm_common=>from_json( EXPORTING json = reply-response CHANGING data = received ).
        CHECK lines( received-choices ) = 1 AND received-choices[ 1 ]-message-role = 'assistant'.
        answer = received-choices[ 1 ]-message-content.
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
    DATA body TYPE string.
    IF resume = abap_true.
      DATA(previous) = zcl_ai_chat_async_pipe=>load_deep_step( id ).
      IF previous-id IS NOT INITIAL AND previous-rounds = rounds AND previous-calls = calls.
        " 接回实际已发送的模型步骤。由检查点重建的 JSON 可能与原请求不同。
        command-step_id = previous-id.
        command-action = 'resume'.
        response = post( path = gc_task_path body = zcl_llm_common=>to_json( data = command compress = abap_false ) timeout = 6 ).
      ENDIF.
    ENDIF.
    IF response-code IS INITIAL OR response-code = 404.
      command-step_id = digest.
      IF zcl_ai_chat_async_pipe=>save_deep_step(
        request_id = id step = VALUE #( id = digest rounds = rounds calls = calls ) ) = abap_false.
        response-code = 500. response-message = '无法保存深度查证模型步骤。'. RETURN.
      ENDIF.
      command-action = 'submit'.
      body = zcl_llm_common=>to_json( data = command compress = abap_false ).
      DATA(last) = strlen( body ) - 1.
      body = body(last) && ',"request":' && request && '}'.
      response = post( path = gc_task_path body = body timeout = 6 ).
    ENDIF.
    IF response-code = 504 AND resume = abap_true AND previous-id IS INITIAL.
      " 兼容尚未保存模型步骤标识的既有检查点。
      command-action = 'resume'.
      response = post( path = gc_task_path body = zcl_llm_common=>to_json( data = command compress = abap_false ) timeout = 6 ).
    ENDIF.
    command-action = 'sync'.
    body = zcl_llm_common=>to_json( data = command compress = abap_false ).
    DATA: start TYPE timestampl, now TYPE timestampl.
    GET TIME STAMP FIELD start.
    WHILE response-code = 202.
      GET TIME STAMP FIELD now.
      IF cl_abap_tstmp=>subtract( tstmp1 = now tstmp2 = start ) >= 94.
        response-code = 504. response-message = '深度查证模型请求超时。'. RETURN.
      ENDIF.
      WAIT UP TO '0.4' SECONDS.
      response = post( path = gc_task_path body = body timeout = 6 ).
    ENDWHILE.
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
