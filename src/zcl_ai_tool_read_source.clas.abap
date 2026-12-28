CLASS zcl_ai_tool_read_source DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    INTERFACES zif_llm_tool.

    TYPES:
      BEGIN OF ty_input,
        object_type TYPE string,
        object_name TYPE string,
        start_line  TYPE i,
        end_line    TYPE i,
        max_lines   TYPE i,
      END OF ty_input.

    TYPES:
      BEGIN OF ty_output,
        status         TYPE string,
        object_type    TYPE string,
        object_name    TYPE string,
        include_name   TYPE string,
        start_line     TYPE i,
        end_line       TYPE i,
        total_lines    TYPE i,
        returned_lines TYPE i,
        truncated      TYPE sap_bool,
        source         TYPE string,
        message        TYPE string,
        range_complete  TYPE sap_bool,
        next_start_line TYPE i,

        " 物理 Include 的整份活动源码指纹。函数相对行号另保留，不与物理行号混用。
        physical_include TYPE string,
        physical_start_line TYPE i,
        physical_end_line TYPE i,
        source_sha256 TYPE string,
        static_index TYPE zcl_ai_code_trace=>ty_index,
      END OF ty_output.

  PRIVATE SECTION.

    DATA:
      output TYPE ty_output.
    DATA mv_last_tool_call_id TYPE string.

ENDCLASS.



CLASS ZCL_AI_TOOL_READ_SOURCE IMPLEMENTATION.


  METHOD zif_llm_tool~execute.

    DATA:
      ls_input  TYPE ty_input,
      ls_result TYPE zcl_ai_repository=>ty_read_result,
      lo_repo   TYPE REF TO zcl_ai_repository.

    FIELD-SYMBOLS:
      <input> TYPE any.


    CLEAR output.
    mv_last_tool_call_id = tool_call_id.

    IF data IS INITIAL.

      output-status =
        'ERROR'.

      output-message =
        'Tool input data is missing.'.

      GET REFERENCE OF output
        INTO result-data.

      result-name =
        'READ_SOURCE'.

      result-tool_call_id =
        tool_call_id.

      RETURN.

    ENDIF.


    ASSIGN data->* TO <input>.


    IF sy-subrc <> 0.

      output-status =
        'ERROR'.

      output-message =
        'Unable to assign tool input data.'.

      GET REFERENCE OF output
        INTO result-data.

      result-name =
        'READ_SOURCE'.

      result-tool_call_id =
        tool_call_id.

      RETURN.

    ENDIF.


    ls_input =
      <input>.


    CREATE OBJECT lo_repo.


    ls_result =
      lo_repo->read_object(
        iv_object_type = ls_input-object_type
        iv_object_name = ls_input-object_name
        iv_start_line  = ls_input-start_line
        iv_end_line    = ls_input-end_line
        iv_max_lines   = ls_input-max_lines ).


    output-object_type =
      ls_result-object_type.

    output-object_name =
      ls_result-object_name.

    output-include_name =
      ls_result-include_name.

    output-start_line =
      ls_result-start_line.

    output-end_line =
      ls_result-end_line.

    output-total_lines =
      ls_result-total_lines.

    output-returned_lines =
      ls_result-returned_lines.

    output-truncated =
      ls_result-truncated.
    output-physical_include = ls_result-physical_include.
    output-physical_start_line = ls_result-physical_start_line.
    output-physical_end_line = ls_result-physical_end_line.
    output-source_sha256 = ls_result-source_sha256.
    output-range_complete = ls_result-range_complete.
    output-next_start_line = ls_result-next_start_line.

    output-source =
      ls_result-source.

    output-message =
      ls_result-message.


    IF ls_result-success = abap_true.

      output-status =
        'OK'.
      TRY.
          IF ls_result-object_type = 'FORM'.
            output-static_index-basis = 'NOT_BUILT_FOR_FORM'.
          ELSE.
            output-static_index = zcl_ai_code_trace=>source_index( ls_result ).
          ENDIF.
        CATCH cx_root.
          CLEAR output-static_index.
      ENDTRY.

    ELSE.

      output-status =
        'ERROR'.

    ENDIF.


    GET REFERENCE OF output
      INTO result-data.


    result-name =
      'READ_SOURCE'.

    result-tool_call_id =
      tool_call_id.

  ENDMETHOD.


  METHOD zif_llm_tool~get_result.

    CLEAR result.
    result-tool_call_id = mv_last_tool_call_id.
    GET REFERENCE OF output
      INTO result-data.

    result-name =
      'READ_SOURCE'.

  ENDMETHOD.


  METHOD zif_llm_tool~get_tool_details.

    DATA:
      ls_input       TYPE ty_input,
      ls_parameters  TYPE zif_llm_tool=>tool_parameters,
      ls_description TYPE zif_llm_tool_parser=>def_description.


    CLEAR result.
    CLEAR ls_parameters.


    ls_parameters-data_desc ?=
      cl_abap_typedescr=>describe_by_data( ls_input ).


    CLEAR ls_description.

    ls_description-fieldname =
      'object_type'.

    ls_description-description =
      'SAP object type. Supported: PROG, INCL, CLAS, INTF, METH, FUNC, FORM.'.

    APPEND ls_description
      TO ls_parameters-descriptions.


    CLEAR ls_description.

    ls_description-fieldname =
      'object_name'.

    ls_description-description =
      'SAP object name. METH: CLASS=>METHOD. FORM: PHYSICAL_INCLUDE=>FORM_NAME or PROGRAM=>FORM_NAME. Reads one complete local routine by physical line without following Includes.'.

    APPEND ls_description
      TO ls_parameters-descriptions.


    CLEAR ls_description.

    ls_description-fieldname =
      'start_line'.

    ls_description-description =
      'Optional first source line to return. Use 1 for the beginning. FORM uses physical lines clipped to the routine.'.

    APPEND ls_description
      TO ls_parameters-descriptions.


    CLEAR ls_description.

    ls_description-fieldname =
      'end_line'.

    ls_description-description =
      'Inclusive last line of the requested range. Use 0 for end of object. Keep the same end_line when paging.'.

    APPEND ls_description
      TO ls_parameters-descriptions.


    CLEAR ls_description.

    ls_description-fieldname =
      'max_lines'.

    ls_description-description =
      'Maximum number of source lines returned. Default 1200, hard maximum 2000.'.

    APPEND ls_description
      TO ls_parameters-descriptions.


    result-name =
      'READ_SOURCE'.

    result-description =
      'Read ABAP source by line. After SEARCH_SOURCE, read around the hit using its object type, name and line. '
      && 'On OK, range_complete means the requested range is exhausted. '
      && 'Continue only at a positive next_start_line, keeping the original end_line. '
      && 'Past EOF returns zero lines. An entire object requires coverage of lines 1 through total_lines. '
      && 'Use physical_include, physical_start_line and source_sha256 for same-version trace alignment. '
      && 'Without them, object-relative lines alone do not identify an Include location.'.

    result-type =
      zif_llm_tool=>type_function.

    result-parameters =
      ls_parameters.

  ENDMETHOD.
ENDCLASS.
