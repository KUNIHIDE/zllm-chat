CLASS zcl_ai_tool_read_ddic DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
    TYPES: BEGIN OF ty_input,
             object_name TYPE string,
             field_name  TYPE string,
             object_type TYPE string,
             include_fixed_values TYPE abap_bool,
           END OF ty_input.
    TYPES ty_field TYPE zcl_ai_repository=>ty_ddic_field.
    TYPES: BEGIN OF ty_output,
             status      TYPE string,
             message     TYPE string,
             object_name TYPE string,
             object_kind TYPE string,
             fields      TYPE zcl_ai_repository=>ty_ddic_fields,
             data_element_detail TYPE zcl_ai_repository=>ty_data_element_detail,
             domain_detail TYPE zcl_ai_repository=>ty_domain_detail,
           END OF ty_output.

  PRIVATE SECTION.
    " 每次调用分配独立结果，同一轮查询两个对象时不会覆盖前一个结果。
    DATA ms_last TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_read_ddic IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA ls_input TYPE ty_input.
    DATA ls_description TYPE zif_llm_tool_parser=>def_description.
    result-name = 'READ_DDIC'.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Read one active SAP Dictionary table, structure, data element or domain. '
      && 'Supply all four parameters. Returns metadata only.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( ls_input ).
    ls_description-fieldname = 'object_name'.
    ls_description-description = 'Exact name for the chosen type, e.g. BAPICUVAL, CU_CHARC or XFELD.'.
    APPEND ls_description TO result-parameters-descriptions.
    ls_description-fieldname = 'field_name'.
    ls_description-description = 'Use an exact field for TABL, or "" for all top-level fields. Use "" for DTEL and DOMA.'.
    APPEND ls_description TO result-parameters-descriptions.
    ls_description-fieldname = 'object_type'.
    ls_description-description = 'Use TABL for a table or structure (default), DTEL for a data element, DOMA for a domain.'.
    APPEND ls_description TO result-parameters-descriptions.
    ls_description-fieldname = 'include_fixed_values'.
    ls_description-description = 'Use true for DOMA fixed values. Use false for domain details only and for all TABL or DTEL requests.'.
    APPEND ls_description TO result-parameters-descriptions.
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA lr_output TYPE REF TO ty_output.
    DATA lo_repo TYPE REF TO zcl_ai_repository.
    DATA ls_result TYPE zcl_ai_repository=>ty_ddic_result.
    FIELD-SYMBOLS <input> TYPE ty_input.
    CREATE DATA lr_output.
    lr_output->status = 'ERROR'.
    IF data IS BOUND.
      ASSIGN data->* TO <input>.
    ENDIF.
    IF <input> IS ASSIGNED.
      " Repository 返回统一的 SUCCESS / MESSAGE；工具只适配对外的 JSON 契约。
      CREATE OBJECT lo_repo.
      ls_result = lo_repo->read_ddic( iv_object_name = <input>-object_name
                                     iv_field_name  = <input>-field_name
                                     iv_object_type = <input>-object_type
                                     iv_include_fixed_values = <input>-include_fixed_values ).
      MOVE-CORRESPONDING ls_result TO lr_output->*.
      IF ls_result-success = abap_true.
        lr_output->status = 'OK'.
      ENDIF.
    ELSE.
      lr_output->message = 'Invalid READ_DDIC input.'.
    ENDIF.
    result-data = lr_output.
    result-name = 'READ_DDIC'.
    result-tool_call_id = tool_call_id.
    ms_last = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = ms_last.
  ENDMETHOD.

ENDCLASS.

