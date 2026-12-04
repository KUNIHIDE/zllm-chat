CLASS zcl_ai_tool_search_sap_docs DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
    CONSTANTS gc_name TYPE string VALUE 'SEARCH_SAP_DOCS'.
    CLASS-METHODS is_private_source IMPORTING name TYPE string RETURNING VALUE(protected_source) TYPE abap_bool.
    TYPES: BEGIN OF ty_input,
             topic_id TYPE string,
             product TYPE string,
             version TYPE string,
             official_url TYPE string,
             section TYPE string,
           END OF ty_input,
           BEGIN OF ty_result,
             status TYPE string,
             message TYPE string,
             topic_id TYPE string,
             requested_product TYPE string,
             requested_version TYPE string,
             attempts TYPE i,
             http_status TYPE i,
             sources TYPE zcl_ai_sap_doc_evidence=>ty_sources,
           END OF ty_result.

  PRIVATE SECTION.
    CONSTANTS gc_destination TYPE rfcdest VALUE 'Z_ASTRBOT_DOCS'.
    CONSTANTS gc_server TYPE rfcdisplay-rfchost VALUE '192.168.30.64'.
    CONSTANTS gc_service TYPE rfcdisplay-rfcsysid VALUE '6185'.
    CONSTANTS gc_config_name TYPE string VALUE 'SAP-DOCS'.
    CONSTANTS gc_username TYPE string VALUE 'zai_sap_docs'.
    CONSTANTS gc_timeout TYPE i VALUE 32.
    CONSTANTS gc_retry_timeout TYPE i VALUE 18.
    CONSTANTS gc_response_max TYPE i VALUE 262144.
    TYPES: BEGIN OF ty_reply,
             status TYPE string,
             http_status TYPE i,
             body TYPE string,
           END OF ty_reply.
    DATA last_result TYPE zif_llm_tool=>tool_result.
    METHODS search IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    METHODS post IMPORTING public_query TYPE string timeout TYPE i RETURNING VALUE(reply) TYPE ty_reply.
    METHODS set_auth IMPORTING request TYPE REF TO if_http_request RETURNING VALUE(configured) TYPE abap_bool.
    METHODS http_status IMPORTING code TYPE i RETURNING VALUE(status) TYPE string.
    METHODS status_message IMPORTING status TYPE string RETURNING VALUE(message) TYPE string.
ENDCLASS.

CLASS zcl_ai_tool_search_sap_docs IMPLEMENTATION.
  METHOD is_private_source.
    DATA(upper) = to_upper( condense( name ) ).
    protected_source = boolc( upper = 'ZCL_AI_TOOL_SEARCH_SAP_DOCS' OR upper CP 'ZCL_AI_TOOL_SEARCH_SAP_DOCS=*' ).
  ENDMETHOD.

  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE ty_input.
    result-name = gc_name.
    result-type = zif_llm_tool=>type_function.
    result-description =
      `Find verified SAP Help excerpts for public SAP behavior. `
      && `Send a catalog topic or the URL supplied by the user. `
      && `Cite only returned sources. Use local tools for ED1 facts.`.
    result-parameters-data_desc ?=
      cl_abap_typedescr=>describe_by_data( input ).
    result-parameters-descriptions = VALUE #(
      ( fieldname = 'topic_id' description =
        `Public catalog topic without user details: `
        && zcl_ai_sap_doc_input=>topic_ids( ) )
      ( fieldname = 'product' description =
        `SAP_ERP, SAP_S4HANA_ON_PREMISE, SAP_S4HANA_CLOUD `
        && `or SAP_NETWEAVER. Use the user's requested product. `
        && `A user-supplied link can identify the product.` )
      ( fieldname = 'version' description =
        `Release explicitly requested by the user (e.g. 6.0 or 2023). `
        && `Leave empty if unspecified.` )
      ( fieldname = 'official_url' description =
        `Copy the full help.sap.com URL from the user's message. `
        && `Keep version and locale parameters. Do not invent URLs.` )
      ( fieldname = 'section' description =
        `PURPOSE, DEFINITION, PREREQUISITES, PROCEDURE or RESULT. `
        && `Leave empty for a general lookup.` ) ).
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO ty_result.
    DATA input TYPE ty_input.
    FIELD-SYMBOLS <input> TYPE any.
    CREATE DATA output.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED AND cl_abap_typedescr=>describe_by_data( <input> )->kind = cl_abap_typedescr=>kind_struct.
      MOVE-CORRESPONDING <input> TO input.
      output->* = search( input ).
    ELSE.
      output->status = 'INVALID_INPUT'.
      output->message = status_message( output->status ).
    ENDIF.
    result-name = gc_name.
    result-tool_call_id = tool_call_id.
    result-data = output.
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.

  METHOD search.
    DATA(prepared) = zcl_ai_sap_doc_input=>prepare(
      iv_topic_id = input-topic_id iv_product = input-product
      iv_version = input-version iv_official_url = input-official_url
      iv_section = input-section
      iv_separate_search = abap_true ).
    result-status = prepared-status.
    result-message = prepared-message.
    CHECK prepared-status = 'OK'.
    result-topic_id = to_upper( condense( input-topic_id ) ).
    result-requested_product = prepared-product.
    result-requested_version = prepared-version.
    DATA(curated) = zcl_ai_sap_doc_evidence=>curated_section(
      iv_topic_id = result-topic_id is_request = prepared ).
    IF curated-status = 'OK'.
      result-status = curated-status.
      result-sources = curated-sources.
      result-message = '本次使用已核实的 SAP Help 知识库章节。'.
      RETURN.
    ENDIF.
    DATA discovery TYPE abap_bool.
    discovery = boolc( prepared-official_url IS INITIAL ).
    DATA topic_terms TYPE string.
    IF discovery = abap_true. topic_terms = prepared-topic_terms. ENDIF.
    DATA(reason) = CONV string( '' ).
    " 自然主题先发现候选，再精确读取唯一目标。显式链接直接读取。
    DO 2 TIMES.
      DATA(timeout) = COND i( WHEN discovery = abap_true
        THEN gc_retry_timeout ELSE gc_timeout ).
      DATA(reply) = post(
        public_query = prepared-public_query timeout = timeout ).
      result-http_status = reply-http_status.
      result-status = reply-status.
      IF reply-http_status IS NOT INITIAL OR reply-status = 'TIMEOUT'
        OR reply-status = 'TRANSPORT_ERROR'.
        ADD 1 TO result-attempts.
      ENDIF.
      IF reply-status <> 'OK'. EXIT. ENDIF.
      DATA exact TYPE abap_bool.
      exact = boolc( discovery = abap_false ).
      DATA(evidence) = zcl_ai_sap_doc_evidence=>parse(
        iv_body = reply-body iv_product = prepared-product
        iv_version = prepared-version iv_url = prepared-official_url
        iv_query = topic_terms iv_focus = prepared-section
        iv_search = discovery iv_exact = exact ).
      result-status = evidence-status.
      result-sources = evidence-sources.
      reason = evidence-reason.
      IF discovery = abap_false OR evidence-status <> 'OK'
        OR evidence-candidate_url IS INITIAL.
        EXIT.
      ENDIF.
      prepared = zcl_ai_sap_doc_input=>prepare(
        iv_topic_id = input-topic_id
        iv_product = prepared-product iv_version = prepared-version
        iv_official_url = evidence-candidate_url
        iv_section = input-section iv_separate_search = abap_true ).
      IF prepared-status <> 'OK'.
        result-status = prepared-status.
        result-message = prepared-message.
        RETURN.
      ENDIF.
      discovery = abap_false.
    ENDDO.
    result-message = status_message( result-status ).
    CASE reason.
      WHEN 'LANGUAGE_UNVERIFIED'.
        result-message = '本次未能核实指定语言的 SAP Help 正文。'.
      WHEN 'LANGUAGE_MISMATCH'.
        result-message = '提取回执中的语言与指定文档不符。'.
      WHEN 'VARIANT_MISMATCH'.
        result-message = '提取回执未核实指定链接及其页面、版本或状态参数。'.
      WHEN 'STATE_UNVERIFIED' OR 'STATE_MISMATCH'.
        result-message = '本次未能核实链接指定的 SAP Help 发布状态。'.
      WHEN 'UNEXPECTED_TOOL_CALL'.
        result-message = '文档服务的实际工具调用与本次查证步骤不符，未采信回执。'.
    ENDCASE.
  ENDMETHOD.

  METHOD post.
    DATA client TYPE REF TO if_http_client.
    DATA: connection_type TYPE rfcdisplay-rfctype,
          server TYPE rfcdisplay-rfchost,
          service TYPE rfcdisplay-rfcsysid,
          ssl TYPE rfcdisplay-rfcsnc,
          proxy_host TYPE rfcdisplay-rfcgwhost,
          proxy_service TYPE rfcdisplay-rfcgwserv,
          path_prefix TYPE string,
          destination_user TYPE rfcdisplay-rfcalias,
          destination_trace TYPE rfcdisplay-rfctrace.
    " 在设置 Bearer 前核对连接属性。SM59 不维护应用密钥。
    CALL FUNCTION 'RFC_READ_HTTP_DESTINATION'
      EXPORTING destination = gc_destination authority_check = space
        bypass_buf = 'X'
      IMPORTING rfctype = connection_type server = server
        servicenr = service ssl = ssl proxy_host = proxy_host
        proxy_service = proxy_service path_prefix = path_prefix
        user = destination_user trace = destination_trace
      EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0.
      reply-status = 'DESTINATION_UNAVAILABLE'.
      RETURN.
    ENDIF.
    IF connection_type <> 'G' OR server <> gc_server
      OR service <> gc_service OR ssl IS NOT INITIAL
      OR proxy_host IS NOT INITIAL OR proxy_service IS NOT INITIAL
      OR path_prefix IS NOT INITIAL
      OR destination_user IS NOT INITIAL
      OR destination_trace = abap_true.
      reply-status = 'DESTINATION_MISMATCH'.
      RETURN.
    ENDIF.

    DATA started TYPE i.
    DATA finished TYPE i.
    GET RUN TIME FIELD started.
    TRY.
        " 从已核对的主机和端口创建请求，避免再次查找目的地时使用不同的缓存目标。
        DATA(endpoint) = |http://{ condense( server ) }|
          && |:{ condense( service ) }/api/v1/chat|.
        cl_http_client=>create_by_url( EXPORTING url = endpoint
          IMPORTING client = client EXCEPTIONS OTHERS = 1 ).
        IF sy-subrc <> 0 OR client IS NOT BOUND.
          reply-status = 'DESTINATION_UNAVAILABLE'.
        ELSE.
          client->propertytype_redirect = if_http_client=>co_disabled.
          client->propertytype_accept_cookie =
            if_http_client=>co_disabled.
          client->propertytype_logon_popup =
            if_http_client=>co_disabled.
          client->request->set_version(
            if_http_request=>co_protocol_version_1_1 ).
          client->request->set_method(
            if_http_request=>co_request_method_post ).
          client->request->set_header_field(
            name = 'Accept' value = 'text/event-stream' ).
          client->request->set_header_field(
            name = 'Accept-Encoding' value = 'identity' ).
          client->request->set_content_type(
            'application/json; charset=utf-8' ).
          DATA: BEGIN OF payload,
                  username TYPE string,
                  session_id TYPE string,
                  config_name TYPE string,
                  message TYPE string,
                  enable_streaming TYPE abap_bool,
                END OF payload.
          payload-username = gc_username.
          payload-session_id = to_lower(
            cl_system_uuid=>create_uuid_c32_static( ) ).
          payload-config_name = gc_config_name.
          payload-message = public_query.
          payload-enable_streaming = abap_true.
          DATA(body) = zcl_llm_common=>to_json(
            data = payload compress = abap_false ).
          client->request->set_data( cl_abap_codepage=>convert_to(
            source = body codepage = 'UTF-8' ) ).
          IF set_auth( client->request ) = abap_false.
            reply-status = 'AUTH_NOT_CONFIGURED'.
            client->close( EXCEPTIONS OTHERS = 1 ).
            RETURN.
          ENDIF.
          client->send( EXPORTING timeout = timeout
            EXCEPTIONS OTHERS = 1 ).
          IF sy-subrc = 0.
            client->receive( EXCEPTIONS OTHERS = 1 ).
          ENDIF.
          IF sy-subrc <> 0.
            GET RUN TIME FIELD finished.
            reply-status = COND #(
              WHEN finished - started >= ( timeout - 1 ) * 1000000
                THEN 'TIMEOUT'
                                   ELSE 'TRANSPORT_ERROR' ).
          ELSE.
            client->response->get_status(
              IMPORTING code = reply-http_status ).
            reply-status = http_status( reply-http_status ).
            IF reply-status = 'OK'.
              DATA(content_type) = to_lower(
                client->response->get_content_type( ) ).
              SPLIT content_type AT ';' INTO content_type
                DATA(parameters).
              IF condense( content_type ) <> 'text/event-stream'.
                reply-status = 'INVALID_RESPONSE'.
              ELSE.
                DATA(bytes) = client->response->get_data( ).
                " 在解码前限制本次文档服务回执的原始字节数。
                DATA(response_max) = 2 * gc_response_max.
                IF xstrlen( bytes ) > response_max.
                  reply-status = 'RESPONSE_TOO_LARGE'.
                ELSE.
                  reply-body = cl_abap_codepage=>convert_from(
                    source = bytes codepage = 'UTF-8' ).
                ENDIF.
              ENDIF.
            ENDIF.
          ENDIF.
        ENDIF.
      CATCH cx_sy_conversion_codepage.
        reply-status = 'INVALID_RESPONSE'.
      CATCH cx_root.
        reply-status = 'TRANSPORT_ERROR'.
    ENDTRY.
    IF client IS BOUND. client->close( EXCEPTIONS OTHERS = 1 ). ENDIF.
  ENDMETHOD.

  METHOD set_auth.
    " 仅在目标 SAP 系统维护轮换后的 AstrBot chat Key。交付源码保持空值。
    CONSTANTS lc_token TYPE string VALUE ``.
    IF lc_token IS INITIAL. RETURN. ENDIF.
    FIND REGEX '^abk_[A-Za-z0-9_-]+$' IN lc_token.
    IF sy-subrc <> 0. RETURN. ENDIF.
    request->set_header_field( name = 'Authorization' value = |Bearer { lc_token }| ).
    configured = abap_true.
  ENDMETHOD.

  METHOD http_status.
    CASE code.
      WHEN 200. status = 'OK'.
      WHEN 401 OR 403. status = 'AUTHORIZATION_DENIED'.
      WHEN 408 OR 504. status = 'TIMEOUT'.
      WHEN 429 OR 503. status = 'SERVICE_BUSY'.
      WHEN OTHERS. status = 'UPSTREAM_ERROR'.
    ENDCASE.
  ENDMETHOD.

  METHOD status_message.
    CASE status.
      WHEN 'OK'. message = '已核实 SAP Help 官方正文，适用产品和版本见各来源。'.
      WHEN 'INVALID_INPUT'. message = '请提供受支持的公开 SAP 主题和目标产品，或直接给出 SAP Help 官方文档链接。'.
      WHEN 'DESTINATION_UNAVAILABLE'. message = 'SAP 文档服务目的地 Z_ASTRBOT_DOCS 未配置或不可用。'.
      WHEN 'DESTINATION_MISMATCH'. message = '请核对 SM59 文档目标的类型、内网地址、端口及路径设置。'.
      WHEN 'AUTH_NOT_CONFIGURED'. message = 'SAP 文档工具尚未维护有效的 AstrBot chat Key。'.
      WHEN 'AUTHORIZATION_DENIED'. message = '文档服务未通过鉴权，请核对 AstrBot chat Key 和授权范围。'.
      WHEN 'TIMEOUT'. message = '文档服务等待超时，未核实正文。'.
      WHEN 'SERVICE_BUSY'. message = '文档服务暂时繁忙，未核实正文。'.
      WHEN 'RESPONSE_TOO_LARGE'. message = '文档服务回执超过处理限额，未核实正文。'.
      WHEN 'INVALID_RESPONSE' OR 'INCOMPLETE_RESPONSE'. message = '文档服务回执无效或未正常结束，未核实正文。'.
      WHEN 'UPSTREAM_ERROR' OR 'TRANSPORT_ERROR'. message = '文档服务或上游请求失败，未核实正文。'.
      WHEN 'PRODUCT_MISMATCH'. message = '本次取到的官方页面属于其他 SAP 产品。'.
      WHEN 'VERSION_MISMATCH'. message = '本次取到的官方正文版本与请求版本不符。'.
      WHEN 'VERSION_UNVERIFIED'. message = '本次未能从官方正文核实请求版本。'.
      WHEN 'TOPIC_UNVERIFIED'. message = '本次取到的页面未能核实所请求的 SAP 主题。'.
      WHEN 'SECTION_UNVERIFIED'. message = '本次取到的页面未能核实所请求的文档章节。'.
      WHEN 'NO_VERIFIED_SOURCE'. message = '这次查询没有核实到请求产品及版本的 SAP Help 正文。'.
      WHEN OTHERS. message = '这次查询未核实 SAP Help 正文。'.
    ENDCASE.
  ENDMETHOD.
ENDCLASS.
