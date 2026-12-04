CLASS zcl_ai_tool_read_org_auth DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
    TYPES ty_code TYPE c LENGTH 4.
    TYPES ty_name TYPE c LENGTH 30.
    TYPES: BEGIN OF ty_input,
             organization_type TYPE string,
             scope TYPE string,
             organization_code TYPE string,
             result_view TYPE string,
           END OF ty_input,
           BEGIN OF ty_organization,
             organization_code TYPE ty_code,
             organization_name TYPE ty_name,
           END OF ty_organization,
           ty_organizations TYPE STANDARD TABLE OF ty_organization WITH EMPTY KEY,
           BEGIN OF ty_capability,
             organization_type TYPE string,
             organization_label TYPE string,
             scope TYPE string,
             default_scope TYPE abap_bool,
             scope_label TYPE string,
             scope_description TYPE string,
             authorization_object TYPE xuobject,
             activity TYPE tact-actvt,
           END OF ty_capability,
           ty_capabilities TYPE STANDARD TABLE OF ty_capability WITH EMPTY KEY.
    TYPES BEGIN OF ty_result.
    INCLUDE TYPE ty_capability.
    TYPES: status TYPE string,
           message TYPE string,
           user_name TYPE syuname,
           client TYPE mandt,
           evidence_basis TYPE string,
           requested_organization_code TYPE ty_code,
           result_view TYPE string,
           authorized_count TYPE i,
           count_complete TYPE abap_bool,
           limited TYPE abap_bool,
           organizations TYPE ty_organizations,
           capabilities TYPE ty_capabilities,
           END OF ty_result.
  PRIVATE SECTION.
    CONSTANTS gc_name TYPE string VALUE 'READ_ORG_AUTHORIZATIONS'.
    CONSTANTS gc_company TYPE string VALUE 'COMPANY_CODE'.
    CONSTANTS gc_plant TYPE string VALUE 'PLANT'.
    CONSTANTS gc_sales TYPE string VALUE 'SALES_ORG'.
    CONSTANTS gc_fi_display TYPE string VALUE 'FI_DOC_DISPLAY'.
    CONSTANTS gc_material_display TYPE string VALUE 'MATERIAL_MASTER_DISPLAY'.
    CONSTANTS gc_sales_display TYPE string VALUE 'SALES_DOCUMENT_DISPLAY'.
    CONSTANTS gc_capabilities TYPE string VALUE 'CAPABILITIES'.
    CONSTANTS gc_display TYPE tact-actvt VALUE '03'.
    CONSTANTS gc_scan_max TYPE i VALUE 2000.
    CONSTANTS gc_result_max TYPE i VALUE 100.
    TYPES: BEGIN OF ty_candidate,
             organization_code TYPE ty_code,
             vtweg TYPE tvta-vtweg,
             spart TYPE tvta-spart,
           END OF ty_candidate,
           ty_candidates TYPE STANDARD TABLE OF ty_candidate WITH EMPTY KEY,
           ty_code_range TYPE RANGE OF ty_code,
           ty_authorized TYPE SORTED TABLE OF ty_code WITH UNIQUE KEY table_line.
    DATA last_result TYPE zif_llm_tool=>tool_result.
    METHODS policies RETURNING VALUE(result) TYPE ty_capabilities.
    METHODS query IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    METHODS check_available IMPORTING auth_object TYPE xuobject RETURNING VALUE(result) TYPE abap_bool.
    METHODS read_candidates IMPORTING scope TYPE string code_filter TYPE ty_code_range
                            RETURNING VALUE(result) TYPE ty_candidates.
    METHODS check_candidate IMPORTING scope TYPE string candidate TYPE ty_candidate
                            RETURNING VALUE(result) TYPE abap_bool.
    METHODS read_names IMPORTING organization_type TYPE string authorized TYPE ty_authorized
                       RETURNING VALUE(result) TYPE ty_organizations.
ENDCLASS.

CLASS zcl_ai_tool_read_org_auth IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE ty_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    DATA(capabilities) = policies( ).
    result-name = gc_name.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Check the current SAP account''s organization-level display permissions. '
      && 'Supported contexts are FI accounting documents by company code, material master by plant, and sales documents by sales area. '
      && 'A positive check applies to this scope only. Individual documents or materials can have additional checks.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'organization_type'.
    desc-description = 'COMPANY_CODE, PLANT, SALES_ORG, or CAPABILITIES to list the supported scopes.'
      && ' Leave all fields empty for CAPABILITIES.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'scope'.
    desc-description = 'Choose a supported scope for the selected organization type. Empty uses its default.'.
    LOOP AT capabilities INTO DATA(policy).
      desc-description = desc-description && | { policy-scope } ({ policy-organization_type }).|.
    ENDLOOP.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'organization_code'.
    desc-description = 'One exact SAP organization code (up to four characters), or empty to check the entire scope.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'result_view'.
    desc-description = 'LIST or empty to return codes and names. COUNT to return a count without a list. For CAPABILITIES leave empty.'.
    APPEND desc TO result-parameters-descriptions.
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO ty_result.
    FIELD-SYMBOLS <input> TYPE ty_input.
    CREATE DATA output.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED.
      output->* = query( <input> ).
    ELSE.
      output->status = 'INVALID_INPUT'.
      output->message = 'Provide organization authorization query parameters.'.
    ENDIF.
    result-name = gc_name.
    result-tool_call_id = tool_call_id.
    result-data = output.
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.

  METHOD policies.
    " 固定业务口径。扩展时同时定义真实候选数据和完整的授权字段。
    APPEND VALUE #( organization_type = gc_company organization_label = '公司代码' scope = gc_fi_display default_scope = abap_true
                    scope_label = 'FI 会计凭证显示' authorization_object = 'F_BKPF_BUK' activity = gc_display
                    scope_description = 'FI accounting-document display at company-code level. Individual documents can require additional authorizations.' ) TO result.
    APPEND VALUE #( organization_type = gc_plant organization_label = '工厂' scope = gc_material_display default_scope = abap_true
                    scope_label = '物料主数据的工厂层级显示' authorization_object = 'M_MATE_WRK' activity = gc_display
                    scope_description = 'Material-master display at plant level. Other checks can restrict particular materials and views.' ) TO result.
    APPEND VALUE #( organization_type = gc_sales organization_label = '销售组织' scope = gc_sales_display default_scope = abap_true
                    scope_label = '销售凭证的销售范围层级显示' authorization_object = 'V_VBAK_VKO' activity = gc_display
                    scope_description = 'Sales-document display in at least one configured sales area per sales organization. '
                      && 'Document types and individual documents can require additional authorizations.' ) TO result.
  ENDMETHOD.

  METHOD query.
    DATA(organization_type) = to_upper( condense( input-organization_type ) ).
    DATA(scope) = to_upper( condense( input-scope ) ).
    DATA(code) = to_upper( condense( input-organization_code ) ).
    DATA(view) = to_upper( condense( input-result_view ) ).
    DATA(capabilities) = policies( ).
    IF ( organization_type IS INITIAL OR organization_type = gc_capabilities ) AND
      scope IS INITIAL AND code IS INITIAL AND view IS INITIAL.
      result-organization_type = gc_capabilities.
      result-result_view = gc_capabilities.
      result-capabilities = capabilities.
      result-status = 'OK'.
      RETURN.
    ENDIF.

    READ TABLE capabilities WITH KEY organization_type = organization_type TRANSPORTING NO FIELDS.
    IF sy-subrc <> 0.
      result-status = 'INVALID_INPUT'.
      result-message = 'Choose COMPANY_CODE, PLANT, SALES_ORG, or CAPABILITIES with other parameters empty.'.
      RETURN.
    ENDIF.
    DATA policy TYPE ty_capability.
    IF scope IS INITIAL.
      READ TABLE capabilities WITH KEY organization_type = organization_type default_scope = abap_true INTO policy.
    ELSE.
      READ TABLE capabilities WITH KEY organization_type = organization_type scope = scope INTO policy.
    ENDIF.
    IF sy-subrc <> 0.
      result-status = 'UNSUPPORTED_SCOPE'.
      result-message = 'This scope is unavailable for the selected organization type. Use CAPABILITIES to see the supported scopes.'.
      RETURN.
    ENDIF.
    IF strlen( code ) > 4 OR code CA '*+?% '.
      result-status = 'INVALID_INPUT'.
      result-message = 'Use an exact organization code of up to four characters or leave it empty.'.
      RETURN.
    ENDIF.
    IF view IS NOT INITIAL AND view <> 'LIST' AND view <> 'COUNT'.
      result-status = 'INVALID_INPUT'.
      result-message = 'The result view must be LIST, COUNT, or empty.'.
      RETURN.
    ENDIF.

    MOVE-CORRESPONDING policy TO result.
    result-user_name = sy-uname.
    result-client = sy-mandt.
    result-requested_organization_code = code.
    result-result_view = COND #( WHEN view = 'COUNT' THEN 'COUNT' ELSE 'LIST' ).
    DATA code_filter TYPE ty_code_range.
    DATA authorized TYPE ty_authorized.
    IF code IS NOT INITIAL.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = result-requested_organization_code ) TO code_filter.
    ENDIF.
    TRY.
        IF check_available( policy-authorization_object ) = abap_false.
          result-status = 'AUTH_CHECK_UNAVAILABLE'.
          result-message = 'The authorization object is unavailable or its check has been deactivated in SAP.'.
          RETURN.
        ENDIF.

        DATA(candidates) = read_candidates( scope = policy-scope code_filter = code_filter ).
        LOOP AT candidates INTO DATA(candidate) TO gc_scan_max.
          READ TABLE authorized WITH TABLE KEY table_line = candidate-organization_code TRANSPORTING NO FIELDS.
          CHECK sy-subrc <> 0.
          IF check_candidate( scope = policy-scope candidate = candidate ) = abap_true.
            INSERT candidate-organization_code INTO TABLE authorized.
          ENDIF.
        ENDLOOP.
        result-evidence_basis = 'AUTHORITY_CHECK_CURRENT_USER'.
        result-authorized_count = lines( authorized ).
        result-count_complete = boolc( lines( candidates ) <= gc_scan_max OR
                                        ( code IS NOT INITIAL AND authorized IS NOT INITIAL ) ).
        IF result-result_view = 'LIST' AND authorized IS NOT INITIAL.
          result-organizations = read_names( organization_type = organization_type authorized = authorized ).
        ENDIF.
      CATCH cx_sy_open_sql_db.
        CLEAR: result-organizations, result-authorized_count, result-count_complete, result-evidence_basis.
        result-status = 'QUERY_UNAVAILABLE'.
        result-message = 'The organization authorization query could not be completed.'.
        RETURN.
    ENDTRY.

    IF result-count_complete = abap_false.
      result-limited = abap_true.
      result-status = 'SEARCH_INCOMPLETE'.
      result-message = 'The scan reached its limit. The reported number is a confirmed lower bound. Use an exact code for a narrower check.'.
    ELSEIF result-result_view = 'LIST' AND result-authorized_count > gc_result_max.
      result-limited = abap_true.
      result-status = 'SEARCH_INCOMPLETE'.
      result-message = 'The total count is complete. The organization list is limited to the first 100 codes.'.
    ELSEIF authorized IS INITIAL.
      result-status = 'NOT_FOUND'.
      result-message = 'No configured organization passed this authorization check in the requested scope.'.
    ELSE.
      result-status = 'OK'.
    ENDIF.
  ENDMETHOD.

  METHOD check_available.
    " 被配置为不检查时 AUTHORITY-CHECK 也可返回 0，不能据此推断用户已获授权。
    DATA matched TYPE xuobject.
    DATA check_flag TYPE usobx_c-okflag.
    SELECT SINGLE objct FROM tobj INTO matched WHERE objct = auth_object.
    CHECK sy-subrc = 0.
    SELECT SINGLE objct FROM tobj_off INTO matched WHERE objct = auth_object.
    CHECK sy-subrc <> 0.
    DATA(app_tcode) = zcl_ai_chat_async_pipe=>effective_tcode( ).
    IF app_tcode IS NOT INITIAL.
      SELECT SINGLE okflag FROM usobx_c INTO check_flag
        WHERE name = app_tcode AND type = 'TR' AND object = auth_object.
      IF sy-subrc <> 0 OR check_flag IS INITIAL OR check_flag = 'U'.
        SELECT SINGLE okflag FROM usobx INTO check_flag
          WHERE name = app_tcode AND type = 'TR' AND object = auth_object.
      ENDIF.
      CHECK check_flag <> 'N'.
    ENDIF.
    result = abap_true.
  ENDMETHOD.

  METHOD read_candidates.
    DATA(fetch) = gc_scan_max + 1.
    CASE scope.
      WHEN gc_fi_display.
        SELECT bukrs AS organization_code FROM t001 INTO CORRESPONDING FIELDS OF TABLE result UP TO fetch ROWS
          WHERE bukrs IN code_filter AND bukrs <> space ORDER BY bukrs.
      WHEN gc_material_display.
        SELECT werks AS organization_code FROM t001w INTO CORRESPONDING FIELDS OF TABLE result UP TO fetch ROWS
          WHERE werks IN code_filter AND werks <> space ORDER BY werks.
      WHEN gc_sales_display.
        " 保留完整销售范围的同一条配置记录，不能分别拼接组织、分销渠道和产品组。
        SELECT tvta~vkorg AS organization_code tvta~vtweg tvta~spart FROM tvta INNER JOIN tvko ON tvko~vkorg = tvta~vkorg
          INTO CORRESPONDING FIELDS OF TABLE result UP TO fetch ROWS
          WHERE tvta~vkorg IN code_filter AND tvta~vkorg <> space AND tvta~vtweg <> space AND tvta~spart <> space
          ORDER BY tvta~vkorg tvta~vtweg tvta~spart.
    ENDCASE.
  ENDMETHOD.

  METHOD check_candidate.
    CASE scope.
      WHEN gc_fi_display.
        AUTHORITY-CHECK OBJECT 'F_BKPF_BUK' ID 'BUKRS' FIELD candidate-organization_code ID 'ACTVT' FIELD gc_display.
      WHEN gc_material_display.
        AUTHORITY-CHECK OBJECT 'M_MATE_WRK' ID 'WERKS' FIELD candidate-organization_code ID 'ACTVT' FIELD gc_display.
      WHEN gc_sales_display.
        AUTHORITY-CHECK OBJECT 'V_VBAK_VKO' ID 'VKORG' FIELD candidate-organization_code
          ID 'VTWEG' FIELD candidate-vtweg ID 'SPART' FIELD candidate-spart ID 'ACTVT' FIELD gc_display.
      WHEN OTHERS.
        RETURN.
    ENDCASE.
    result = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD read_names.
    DATA code_filter TYPE ty_code_range.
    DATA names TYPE ty_organizations.
    " 仅对已通过授权并会显示的组织读取名称，空范围不允许进入数据库查询。
    LOOP AT authorized INTO DATA(code) TO gc_result_max.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = code ) TO code_filter.
      APPEND VALUE #( organization_code = code ) TO result.
    ENDLOOP.
    CHECK code_filter IS NOT INITIAL.
    CASE organization_type.
      WHEN gc_company.
        SELECT bukrs butxt FROM t001 INTO TABLE names WHERE bukrs IN code_filter ORDER BY bukrs.
      WHEN gc_plant.
        SELECT werks name1 FROM t001w INTO TABLE names WHERE werks IN code_filter ORDER BY werks.
      WHEN gc_sales.
        SELECT vkorg vtext FROM tvkot INTO TABLE names WHERE spras = sy-langu AND vkorg IN code_filter ORDER BY vkorg.
    ENDCASE.
    LOOP AT result ASSIGNING FIELD-SYMBOL(<organization>).
      READ TABLE names INTO DATA(name) WITH KEY organization_code = <organization>-organization_code BINARY SEARCH.
      IF sy-subrc = 0.
        <organization>-organization_name = name-organization_name.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
