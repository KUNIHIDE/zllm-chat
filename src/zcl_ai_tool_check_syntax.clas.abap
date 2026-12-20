CLASS zcl_ai_tool_check_syntax DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
ENDCLASS.

CLASS zcl_ai_tool_check_syntax IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE zcl_ai_syntax_check=>ty_input.
    DATA desc TYPE zif_llm_tool_parser=>def_description.
    result-name = 'CHECK_SYNTAX'.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Run SAP ABAP syntax checking on an active repository object or a complete standalone draft in memory. '
      && 'Read status, processed and checked_object_name for the actual result and scope. '
      && 'A method checks its whole class. Use read_source_args only for repository diagnostics. Drafts are never activated or executed.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    desc-fieldname = 'object_type'.
    desc-description = 'ACTIVE only: PROG, INCL, CLAS or METH.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'object_name'.
    desc-description = 'Exact repository name; for METH use CLASS=>METHOD or CLASS=>INTERFACE~METHOD.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'package_name'.
    desc-description = 'Exact package of the requested object. Use an empty string for any visible package.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'main_program'.
    desc-description = 'INCL only: exact main program. Leave empty to resolve it automatically. '
      && 'If more than one applies, select a returned candidate.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'max_messages'.
    desc-description = 'Display at most 1..50 diagnostics. Use 0 for the default of 20. Counts include omitted diagnostics.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'mode'.
    desc-description = 'ACTIVE (default if omitted) for a repository object; DRAFT for the supplied standalone source.'.
    APPEND desc TO result-parameters-descriptions.
    desc-fieldname = 'draft_source'.
    desc-description = 'DRAFT only: exact full report, no Markdown, starting with REPORT or PROGRAM, at most 32768 characters and 1000 lines. '
      && 'Omit repository parameters. Reports only the first syntax error. Fragments and repository INCLUDEs require a different context.'.
    APPEND desc TO result-parameters-descriptions.
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA input TYPE REF TO zcl_ai_syntax_check=>ty_input.
    DATA output TYPE REF TO zcl_ai_syntax_check=>ty_result.
    CREATE DATA output.
    " 校验实参类型。即使调用参数损坏也返回带原始调用编号的结构化错误。
    TRY.
        input ?= data.
      CATCH cx_sy_move_cast_error.
        CLEAR input.
    ENDTRY.
    IF input IS BOUND.
      output->* = NEW zcl_ai_syntax_check( )->check_syntax( input->* ).
    ELSE.
      output->status = 'INVALID_INPUT'.
      output->message = 'Expected syntax check arguments.'.
    ENDIF.
    result-name = 'CHECK_SYNTAX'.
    result-tool_call_id = tool_call_id.
    result-data = output.
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.

