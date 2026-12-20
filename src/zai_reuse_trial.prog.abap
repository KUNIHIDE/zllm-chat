REPORT zai_reuse_trial.

PARAMETERS p_tool TYPE zai_reuse_appr-tool_name OBLIGATORY.
PARAMETERS p_input TYPE c LENGTH 255 DEFAULT '{}'.

START-OF-SELECTION.
  DATA(tool) = zcl_ai_tool_catalog=>for_trial( CONV string( p_tool ) ).
  IF tool IS NOT BOUND.
    WRITE / '当前账号没有该候选版本的试用许可。'.
    RETURN.
  ENDIF.
  TRY.
      DATA(details) = tool->get_tool_details( ).
      DATA arguments TYPE REF TO data.
      CREATE DATA arguments TYPE HANDLE details-parameters-data_desc.
      ASSIGN arguments->* TO FIELD-SYMBOL(<arguments>).
      zcl_llm_common=>from_json( EXPORTING json = CONV string( p_input ) CHANGING data = <arguments> ).
      DATA(id) = cl_system_uuid=>create_uuid_c32_static( ).
      DATA(result) = tool->execute( data = arguments tool_call_id = CONV string( id ) ).
      IF result-data IS BOUND AND result-name = details-name AND result-tool_call_id = id.
        ASSIGN result-data->* TO FIELD-SYMBOL(<output>).
        WRITE / zcl_llm_common=>to_json( data = <output> ).
      ELSE.
        WRITE / '候选工具没有返回可核对的结果。'.
      ENDIF.
    CATCH cx_root.
      WRITE / '试用输入无效或候选工具执行失败。'.
  ENDTRY.
