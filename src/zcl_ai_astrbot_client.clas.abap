CLASS zcl_ai_astrbot_client DEFINITION
  PUBLIC INHERITING FROM zcl_llm_client_base FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CONSTANTS model_id TYPE zllm_model VALUE 'ZAI_ASTRBOT'.
    CONSTANTS route_model TYPE string VALUE 'sap-main'.
    CLASS-METHODS create_chat
      RETURNING VALUE(result) TYPE REF TO zif_llm_client
      RAISING zcx_llm_validation zcx_llm_authorization.
    CLASS-METHODS get_client
      IMPORTING client_config TYPE zllm_clnt_config provider_config TYPE zllm_providers
      RETURNING VALUE(result) TYPE REF TO zif_llm_client_int
      RAISING zcx_llm_validation zcx_llm_authorization.
    CLASS-METHODS complete_image IMPORTING body TYPE string
      RETURNING VALUE(result) TYPE zif_llm_http_client_wrapper=>response
      RAISING zcx_llm_validation zcx_llm_authorization zcx_llm_http_error.
    CLASS-METHODS fetch_knowledge IMPORTING body TYPE string official TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(result) TYPE zif_llm_http_client_wrapper=>response
      RAISING zcx_llm_validation zcx_llm_authorization zcx_llm_http_error.
    CLASS-METHODS extract_attachments IMPORTING body TYPE string
      RETURNING VALUE(result) TYPE zif_llm_http_client_wrapper=>response
      RAISING zcx_llm_validation zcx_llm_authorization zcx_llm_http_error.
    TYPES: BEGIN OF ty_deep_task,
             id TYPE sysuuid_c32, rounds TYPE i, calls TYPE i, resume TYPE abap_bool,
             started_at TYPE timestampl, remaining_ms TYPE i, stop_reason TYPE string,
           END OF ty_deep_task.
    CLASS-METHODS set_deep_task IMPORTING id TYPE sysuuid_c32 OPTIONAL rounds TYPE i DEFAULT 0
      calls TYPE i DEFAULT 0 resume TYPE abap_bool DEFAULT abap_false remaining_ms TYPE i DEFAULT 1800000.
    CLASS-METHODS record_deep_end IMPORTING id TYPE sysuuid_c32 json TYPE string.
    CLASS-METHODS get_deep_task RETURNING VALUE(task) TYPE ty_deep_task.
    CLASS-METHODS cancel_deep_task IMPORTING id TYPE sysuuid_c32 RETURNING VALUE(canceled) TYPE abap_bool
      RAISING zcx_llm_validation zcx_llm_authorization.
    CONSTANTS output_limit TYPE string VALUE 'OUTPUT_TOKEN_LIMIT'.
    TYPES: BEGIN OF ty_deep_result, answer TYPE string, reason TYPE string, END OF ty_deep_result.
    CLASS-METHODS recover_deep_result IMPORTING id TYPE sysuuid_c32 RETURNING VALUE(result) TYPE ty_deep_result
      RAISING zcx_llm_validation zcx_llm_authorization.
    CLASS-METHODS output_notice IMPORTING partial TYPE string OPTIONAL RETURNING VALUE(text) TYPE string.
    CLASS-METHODS recover_deep_task IMPORTING id TYPE sysuuid_c32 RETURNING VALUE(answer) TYPE string
      RAISING zcx_llm_validation zcx_llm_authorization.
    METHODS constructor
      IMPORTING client_config TYPE zllm_clnt_config provider_config TYPE zllm_providers
      RAISING zcx_llm_validation zcx_llm_authorization.
  PROTECTED SECTION.
    METHODS get_http_client REDEFINITION.
    METHODS get_chat_endpoint REDEFINITION.
    METHODS set_auth REDEFINITION.
    METHODS create_structured_output REDEFINITION.
  PRIVATE SECTION.
    CLASS-DATA ms_deep_task TYPE ty_deep_task.
    CLASS-METHODS check_route RAISING zcx_llm_validation.
    CLASS-METHODS post_bridge IMPORTING endpoint TYPE string body TYPE string
      RETURNING VALUE(result) TYPE zif_llm_http_client_wrapper=>response
      RAISING zcx_llm_validation zcx_llm_authorization zcx_llm_http_error.
ENDCLASS.

CLASS zcl_ai_astrbot_client IMPLEMENTATION.
  METHOD check_route.
    DATA provider_class TYPE zllm_providers-provider_class.
    SELECT SINGLE p~provider_class INTO provider_class
      FROM zllm_clnt_config AS m INNER JOIN zllm_providers AS p
        ON p~provider_name = m~provider_name
      WHERE m~model = model_id.
    IF sy-subrc <> 0 OR provider_class <> 'ZCL_AI_ASTRBOT_CLIENT'.
      RAISE EXCEPTION TYPE zcx_llm_validation EXPORTING
        textid = zcx_llm_validation=>provider_does_not_exist attr1 = 'ZAI_ASTRBOT'.
    ENDIF.
  ENDMETHOD.

  METHOD create_chat.
    check_route( ).
    result = zcl_llm_factory=>get_client( model_id ).
  ENDMETHOD.

  METHOD get_client.
    CREATE OBJECT result TYPE zcl_ai_astrbot_client
      EXPORTING client_config = client_config provider_config = provider_config.
  ENDMETHOD.

  METHOD constructor.
    super->constructor( client_config = client_config provider_config = provider_config ).
    IF client_config-provider_model <> route_model OR provider_config-rfc_destination IS INITIAL.
      RAISE EXCEPTION TYPE zcx_llm_validation EXPORTING
        textid = zcx_llm_validation=>provider_does_not_exist attr1 = 'ZAI_ASTRBOT / sap-main'.
    ENDIF.
    initialize( ).
  ENDMETHOD.

  METHOD get_http_client.
    CREATE OBJECT client TYPE lcl_astrbot_http EXPORTING destination = provider_config-rfc_destination.
  ENDMETHOD.

  METHOD get_chat_endpoint.
    result = '/api/v1/webhooks/platforms/zllm-chat-model'.
  ENDMETHOD.

  METHOD set_auth.
    " 主模型走内网入口，不发送应用凭据。
  ENDMETHOD.

  METHOD create_structured_output.
    CREATE OBJECT result TYPE zcl_llm_so_js_oa.
  ENDMETHOD.

  METHOD complete_image.
    check_route( ).
    DATA configured TYPE REF TO zcl_ai_astrbot_client.
    configured ?= zcl_llm_factory=>get_client_int( model_id ).
    configured->client->set_url( configured->get_chat_endpoint( ) ).
    result = configured->client->communicate( request = body session_id = configured->id msg = 1 ).
  ENDMETHOD.

  METHOD fetch_knowledge.
    result = post_bridge( body = body endpoint = COND #( WHEN official = abap_true
      THEN '/api/v1/webhooks/platforms/zllm-chat-sap-help' ELSE '/api/v1/webhooks/platforms/zllm-chat-knowledge' ) ).
  ENDMETHOD.

  METHOD extract_attachments.
    result = post_bridge( body = body endpoint = '/api/v1/webhooks/platforms/zllm-chat-attachments' ).
  ENDMETHOD.

  METHOD post_bridge.
    check_route( ).
    DATA configured TYPE REF TO zcl_ai_astrbot_client.
    configured ?= zcl_llm_factory=>get_client_int( model_id ).
    DATA http TYPE REF TO zif_llm_http_client_wrapper.
    CREATE OBJECT http TYPE lcl_astrbot_http
      EXPORTING destination = configured->provider_config-rfc_destination.
    http->set_url( endpoint ).
    result = http->communicate( request = body session_id = configured->id msg = 1 ).
  ENDMETHOD.

  METHOD set_deep_task.
    ms_deep_task = VALUE #( id = id rounds = rounds calls = calls resume = resume ).
    IF id IS NOT INITIAL.
      GET TIME STAMP FIELD ms_deep_task-started_at.
      ms_deep_task-remaining_ms = remaining_ms.
    ENDIF.
  ENDMETHOD.

  METHOD record_deep_end.
    " 只接受本题深度通道的结构化元数据。普通答复和旧插件不猜测停止原因。
    CHECK id IS NOT INITIAL AND id = ms_deep_task-id.
    CLEAR ms_deep_task-stop_reason.
    CHECK json CS '"zai_state"'.
    DATA: BEGIN OF status, zai_state TYPE string, zai_reason TYPE string, END OF status.
    TRY.
        zcl_llm_common=>from_json( EXPORTING json = json CHANGING data = status ).
      CATCH cx_root.
        RETURN.
    ENDTRY.
    CHECK status-zai_state = 'PARTIAL'.
    CASE status-zai_reason.
      WHEN 'NO_NEW_EVIDENCE' OR 'SAP_CALL_LIMIT' OR output_limit. ms_deep_task-stop_reason = status-zai_reason.
      WHEN OTHERS. ms_deep_task-stop_reason = 'REMOTE_PARTIAL'.
    ENDCASE.
  ENDMETHOD.

  METHOD get_deep_task.
    task = ms_deep_task.
  ENDMETHOD.

  METHOD cancel_deep_task.
    check_route( ).
    DATA configured TYPE REF TO zcl_ai_astrbot_client.
    configured ?= zcl_llm_factory=>get_client_int( model_id ).
    DATA transport TYPE REF TO lcl_astrbot_http.
    transport ?= configured->client.
    canceled = transport->cancel_task( id ).
  ENDMETHOD.

  METHOD output_notice.
    " 普通问答与深度查证共用输出上限提示，保留本次已生成的可见部分。
    text = '模型本次输出已达 Token 上限。'.
    IF partial IS INITIAL.
      text = text && '未生成可显示的正文，请缩小问题范围或分步提问。'.
    ELSE.
      text = text && '下文有截断，代码或步骤可能不完整。' && cl_abap_char_utilities=>newline
        && cl_abap_char_utilities=>newline && partial.
    ENDIF.
  ENDMETHOD.

  METHOD recover_deep_task.
    DATA(result) = recover_deep_result( id ).
    IF result-reason = output_limit.
      answer = output_notice( result-answer ).
    ELSE.
      answer = result-answer.
    ENDIF.
  ENDMETHOD.

  METHOD recover_deep_result.
    check_route( ).
    DATA configured TYPE REF TO zcl_ai_astrbot_client.
    configured ?= zcl_llm_factory=>get_client_int( model_id ).
    DATA transport TYPE REF TO lcl_astrbot_http.
    transport ?= configured->client.
    transport->recover_task( EXPORTING id = id IMPORTING answer = result-answer reason = result-reason ).
  ENDMETHOD.
ENDCLASS.
