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
        cl_http_utility=>set_request_uri( request = http->request uri = mv_path ).
        http->request->set_content_type( 'application/json; charset=utf-8' ).
        http->request->set_header_field( name = 'Accept' value = 'application/json' ).
        http->request->set_data( cl_abap_codepage=>convert_to( request ) ).
        http->send( EXPORTING timeout = 100 EXCEPTIONS OTHERS = 1 ).
        IF sy-subrc = 0. http->receive( EXCEPTIONS OTHERS = 1 ). ENDIF.
        IF sy-subrc <> 0.
          response-code = 504.
          response-message = 'AstrBot 通信失败或等待超时。'.
        ELSE.
          http->response->get_status( IMPORTING code = response-code ).
          IF response-code = 200.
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
