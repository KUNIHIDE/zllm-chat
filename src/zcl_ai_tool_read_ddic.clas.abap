CLASS zcl_ai_tool_read_ddic DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
    TYPES: BEGIN OF ty_input,
             object_name TYPE string,
             field_name  TYPE string,
             field_description TYPE string,
             object_type TYPE string,
             package_name TYPE string,
             include_fixed_values TYPE abap_bool,
           END OF ty_input.
    TYPES ty_field TYPE zcl_ai_repository=>ty_ddic_field.
    TYPES: BEGIN OF ty_output,
             status      TYPE string,
             message     TYPE string,
             object_name TYPE string,
             object_kind TYPE string,
             package_name TYPE string,
             fields      TYPE zcl_ai_repository=>ty_ddic_fields,
             field_match_status TYPE string,
             field_candidates TYPE zcl_ai_field_matcher=>ty_hits,
             field_candidate_count TYPE i,
             data_element_detail TYPE zcl_ai_repository=>ty_data_element_detail,
             domain_detail TYPE zcl_ai_repository=>ty_domain_detail,
           END OF ty_output.

  PRIVATE SECTION.
    CONSTANTS gc_max_match_fields TYPE i VALUE 2048.
    CONSTANTS gc_max_candidates TYPE i VALUE 20.
    " 每次调用分配独立结果，同一轮查询两个对象时不会覆盖前一个结果。
    DATA ms_last TYPE zif_llm_tool=>tool_result.
    CLASS-METHODS read_request IMPORTING input TYPE ty_input RETURNING VALUE(output) TYPE ty_output.
    CLASS-METHODS package_matches IMPORTING input TYPE ty_input object_type TYPE string package_name TYPE string
      RETURNING VALUE(matched) TYPE abap_bool.
    CLASS-METHODS match_description IMPORTING description TYPE string directory TYPE zcl_ai_repository=>ty_ddic_result
      CHANGING output TYPE ty_output.
ENDCLASS.

CLASS zcl_ai_tool_read_ddic IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA ls_input TYPE ty_input.
    DATA ls_description TYPE zif_llm_tool_parser=>def_description.
    result-name = 'READ_DDIC'.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Read active SAP Dictionary metadata. Resolve a user-supplied field description within one exact table or structure. '
      && 'Returns a unique match or the candidate fields for clarification.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( ls_input ).
    ls_description-fieldname = 'object_name'.
    ls_description-description = 'Exact name for the chosen type, e.g. BAPICUVAL, CU_CHARC or XFELD.'.
    APPEND ls_description TO result-parameters-descriptions.
    ls_description-fieldname = 'field_name'.
    ls_description-description = 'Exact technical field for TABL. Takes priority over field_description. Use "" when omitted.'.
    APPEND ls_description TO result-parameters-descriptions.
    ls_description-fieldname = 'field_description'.
    ls_description-description = 'User-supplied field description or DDIC label, including Chinese, in this exact TABL object. '
      && 'Use only with an empty field_name. Empty for all fields, DTEL or DOMA. Ask the user to choose if ambiguous.'.
    APPEND ls_description TO result-parameters-descriptions.
    ls_description-fieldname = 'object_type'.
    ls_description-description = 'Use TABL for a table or structure (default), DTEL for a data element, DOMA for a domain.'.
    APPEND ls_description TO result-parameters-descriptions.
    ls_description-fieldname = 'package_name'.
    ls_description-description = 'Exact package of the object if specified by the user. Use "" when omitted.'.
    APPEND ls_description TO result-parameters-descriptions.
    ls_description-fieldname = 'include_fixed_values'.
    ls_description-description = 'Use true for DOMA fixed values. Use false for domain details only and for all TABL or DTEL requests.'.
    APPEND ls_description TO result-parameters-descriptions.
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA lr_output TYPE REF TO ty_output.
    FIELD-SYMBOLS <input> TYPE any.
    CREATE DATA lr_output.
    IF data IS BOUND.
      ASSIGN data->* TO <input>.
    ENDIF.
    IF <input> IS ASSIGNED AND cl_abap_typedescr=>describe_by_data( <input> )->kind = cl_abap_typedescr=>kind_struct.
      DATA(ls_input) = VALUE ty_input( ).
      MOVE-CORRESPONDING <input> TO ls_input.
      lr_output->* = read_request( ls_input ).
    ELSE.
      lr_output->status = 'ERROR'.
      lr_output->message = 'Invalid READ_DDIC input.'.
    ENDIF.
    result-data = lr_output.
    result-name = 'READ_DDIC'.
    result-tool_call_id = tool_call_id.
    ms_last = result.
  ENDMETHOD.

  METHOD read_request.
    DATA(lv_kind) = to_upper( condense( input-object_type ) ).
    IF lv_kind IS INITIAL. lv_kind = 'TABL'. ENDIF.
    DATA(lv_package) = to_upper( condense( input-package_name ) ).
    output-status = 'ERROR'.
    IF lv_package IS NOT INITIAL.
      IF package_matches( input = input object_type = lv_kind package_name = lv_package ) = abap_false.
        output-message = '指定包中没有可读取的匹配对象。'. RETURN.
      ENDIF.
    ENDIF.

    DATA(lv_match_description) = CONV abap_bool( boolc( condense( input-field_name ) = ''
                                                        AND input-field_description IS NOT INITIAL ) ).
    IF lv_match_description = abap_true.
      FIND REGEX '[[:cntrl:]]' IN input-field_description.
      IF lv_kind <> 'TABL' OR sy-subrc = 0 OR condense( input-field_description ) = '' OR strlen( input-field_description ) > 120.
        output-message = '字段说明只用于一个确切的表或结构，请提供有效的字段标签。'. RETURN.
      ENDIF.
    ENDIF.

    " 沿用 Repository 的活动对象范围和 S_DEVELOP 元数据权限检查。
    DATA(ls_result) = NEW zcl_ai_repository( )->read_ddic( iv_object_name = input-object_name
      iv_field_name = input-field_name iv_object_type = input-object_type iv_include_fixed_values = input-include_fixed_values ).
    MOVE-CORRESPONDING ls_result TO output.
    CHECK ls_result-success = abap_true.
    output-package_name = lv_package.
    IF lv_match_description = abap_true.
      CLEAR output-fields.
      match_description( EXPORTING description = input-field_description directory = ls_result CHANGING output = output ).
    ELSE.
      output-status = 'OK'.
    ENDIF.
  ENDMETHOD.

  METHOD package_matches.
    CHECK zcl_ai_tool_read_table_data=>authority_enabled( auth_object = 'S_DEVELOP' transaction = 'ZAI' ) = abap_true.
    DATA(lv_name) = to_upper( condense( input-object_name ) ).
    CHECK ( object_type = 'TABL' OR object_type = 'DTEL' OR object_type = 'DOMA' )
      AND lv_name IS NOT INITIAL AND strlen( lv_name ) <= 30 AND lv_name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/'
      AND strlen( package_name ) <= 30 AND package_name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'.
    DATA lv_type TYPE tadir-object.
    DATA lv_object TYPE tadir-obj_name.
    DATA lv_package TYPE tadir-devclass.
    lv_type = object_type.
    lv_object = lv_name.
    lv_package = package_name.
    SELECT SINGLE devclass FROM tadir INTO lv_package WHERE pgmid = 'R3TR' AND object = lv_type
      AND obj_name = lv_object AND devclass = lv_package AND delflag = space.
    CHECK sy-subrc = 0.
    AUTHORITY-CHECK OBJECT 'S_DEVELOP' ID 'ACTVT' FIELD '03' ID 'DEVCLASS' FIELD lv_package
      ID 'OBJTYPE' FIELD lv_type ID 'OBJNAME' FIELD lv_object ID 'P_GROUP' DUMMY.
    matched = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD match_description.
    IF lines( directory-fields ) > gc_max_match_fields.
      output-status = 'LIMIT_EXCEEDED'.
      output-message = '字段目录超出匹配上限，请指定技术字段名。'. RETURN.
    ENDIF.
    DATA lt_eligible TYPE zcl_ai_field_matcher=>ty_definitions.
    LOOP AT directory-fields INTO DATA(ls_field).
      APPEND VALUE #( fieldname = ls_field-field_name fieldtext = ls_field-field_text ) TO lt_eligible.
    ENDLOOP.
    DATA(ls_match) = zcl_ai_field_matcher=>match_ddic( object_name = CONV ddobjname( directory-object_name )
      label = description eligible = lt_eligible ).
    output-field_match_status = ls_match-status.
    output-field_candidate_count = lines( ls_match-candidates ).
    output-field_candidates = ls_match-candidates.
    IF output-field_candidate_count > gc_max_candidates.
      DATA(lv_limit) = gc_max_candidates + 1.
      DELETE output-field_candidates FROM lv_limit.
    ENDIF.
    CASE ls_match-status.
      WHEN 'EXACT' OR 'UNIQUE'.
        IF output-field_candidate_count = 1.
          DATA(lv_field_name) = CONV string( ls_match-candidates[ 1 ]-field_name ).
          READ TABLE directory-fields INTO ls_field WITH KEY field_name = lv_field_name.
          IF sy-subrc = 0.
            APPEND ls_field TO output-fields.
            output-status = 'OK'. RETURN.
          ENDIF.
        ENDIF.
        output-message = '匹配结果无法核实，请指定技术字段名。'.
      WHEN 'AMBIGUOUS'.
        output-status = 'AMBIGUOUS'.
        IF output-field_candidate_count > gc_max_candidates.
          output-message = |字段说明匹配 { output-field_candidate_count } 个字段，仅列出前 { gc_max_candidates } 个。请指定技术字段名或提供更准确的标签。|.
        ELSE.
          output-message = |字段说明匹配 { output-field_candidate_count } 个字段，请从候选中指定技术字段名。|.
        ENDIF.
      WHEN 'NO_MATCH'.
        output-status = 'NO_MATCH'.
        output-message = '当前对象的活动字段说明没有匹配项，请提供技术字段名或更准确的标签。'.
      WHEN OTHERS.
        output-message = '字段匹配暂时不可用。'.
    ENDCASE.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = ms_last.
  ENDMETHOD.

ENDCLASS.

