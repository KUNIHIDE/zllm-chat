CLASS zcl_ai_tool_generate_file DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
    CONSTANTS gc_name TYPE string VALUE 'GENERATE_FILE'.
    TYPES: BEGIN OF ty_input,
             format TYPE string,
             filename TYPE string,
             content TYPE string,
             source_call_id TYPE string,
           END OF ty_input,
           BEGIN OF ty_result,
             status TYPE string,
             message TYPE string,
             file TYPE zcl_ai_chat_files=>ty_file,
           END OF ty_result.
    METHODS configure IMPORTING available TYPE i query_receipt TYPE string OPTIONAL query_problem TYPE string OPTIONAL.

  PRIVATE SECTION.
    DATA last_result TYPE zif_llm_tool=>tool_result.
    DATA remaining TYPE i.
    DATA receipt TYPE string.
    DATA source_error TYPE string.
    METHODS generate IMPORTING input TYPE ty_input RETURNING VALUE(output) TYPE ty_result.
ENDCLASS.

CLASS zcl_ai_tool_generate_file IMPLEMENTATION.
  METHOD configure.
    remaining = available.
    receipt = query_receipt.
    source_error = query_problem.
  ENDMETHOD.

  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE ty_input.
    result-name = gc_name.
    result-type = zif_llm_tool=>type_function.
    result-description = 'Create a downloadable file under this reply only when the user asks for a file. '
      && 'CSV/XLSX must use actual READ_TABLE_DATA results from this turn. Never copy query values into text arguments for CSV/XLSX. '
      && 'For a diagnostic report, leave content empty with MD or TXT to export the final published answer including evidence. '
      && 'ABAP is raw source text for download, not execution, activation or repository modification.'.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    APPEND VALUE #( fieldname = 'format' description = 'MD, CSV, TXT, ABAP or XLSX.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'filename' description = 'Suggested filename with no path. The SAP server adds the extension.' )
      TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'content' description = 'Raw text for a text draft or unfenced ABAP. Omit for final-answer reports and all spreadsheet formats.' )
      TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'source_call_id' description = 'CSV/XLSX only. Use the matching READ_TABLE_DATA tool call ID; optional if exactly one result has rows.' )
      TO result-parameters-descriptions.
  ENDMETHOD.

  METHOD generate.
    output-status = 'INVALID_INPUT'.
    DATA(format) = to_upper( condense( input-format ) ).
    IF format = 'MARKDOWN'. format = 'MD'. ENDIF.
    DATA(name) = zcl_ai_chat_files=>filename( title = input-filename format = format ).
    IF name IS INITIAL OR strlen( input-filename ) > 240.
      output-message = '请选择 MD、CSV、TXT、ABAP 或 XLSX，文件名最多 240 字符。'. RETURN.
    ENDIF.
    IF remaining <= 0.
      output-status = 'FILE_LIMIT'. output-message = '本题或当前会话已达到文件数量上限。'. RETURN.
    ENDIF.
    DATA(blob) = VALUE zcl_ai_chat_files=>ty_blob( file-filename = name file-format = format ).
    TRY.
        blob-file-id = cl_system_uuid=>create_uuid_c32_static( ).
        IF format = 'CSV' OR format = 'XLSX'.
          IF input-content IS NOT INITIAL.
            output-message = '表格文件由本题的 SAP 数据回执生成，请省略 content。'. RETURN.
          ENDIF.
          IF receipt IS INITIAL.
            output-status = 'NO_QUERY_RESULT'.
            output-message = COND #( WHEN source_error IS NOT INITIAL THEN source_error
              ELSE '请先使用 READ_TABLE_DATA 取得本题可导出的实际查询行。' ).
            RETURN.
          ENDIF.
          DATA rows TYPE zcl_ai_tool_read_table_data=>ty_result.
          zcl_llm_common=>from_json( EXPORTING json = receipt CHANGING data = rows ).
          blob-file-row_count = lines( rows-rows ).
          blob-file-limited = boolc( rows-more_rows = abap_true OR rows-projection_limited = abap_true ).
          blob-body = zcl_ai_chat_files=>make_table( data = rows format = format ).
        ELSEIF input-source_call_id IS NOT INITIAL.
          output-message = 'source_call_id 只适用于 CSV 和 XLSX。'. RETURN.
        ELSEIF input-content IS INITIAL AND format <> 'ABAP'.
          blob-file-from_answer = abap_true.
        ELSE.
          FIND REGEX '^[[:space:]]*```' IN input-content.
          IF format = 'ABAP' AND sy-subrc = 0.
            output-message = 'ABAP 文件需要原始源码，请去掉 Markdown 代码围栏。'. RETURN.
          ENDIF.
          blob-body = zcl_ai_chat_files=>make_text( input-content ).
        ENDIF.
        IF blob-file-from_answer = abap_false.
          IF blob-body IS INITIAL.
            output-status = 'EMPTY_OR_TOO_LARGE'.
            output-message = '文件内容为空、格式不完整或超过单文件 512 KiB 上限。'. RETURN.
          ENDIF.
          blob-file-bytes = xstrlen( blob-body ).
          IF zcl_ai_chat_files=>stage( blob ) = abap_false.
            output-status = 'FILE_SAVE_FAILED'. output-message = '暂时无法保存生成的文件。'. RETURN.
          ENDIF.
        ENDIF.
        output-status = 'OK'.
        output-file = blob-file.
        output-message = COND #( WHEN blob-file-from_answer = abap_true THEN '将把最终发布的答复保存为文件。'
          WHEN blob-file-limited = abap_true THEN '文件覆盖本次回执中的已返回行和列，原查询有截断。'
          ELSE '文件已生成，将随本题答复归档。' ).
        SUBTRACT 1 FROM remaining.
      CATCH cx_root.
        output-status = 'FILE_GENERATION_FAILED'.
        output-message = '无法生成指定格式的文件。'.
    ENDTRY.
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA input TYPE REF TO ty_input.
    DATA output TYPE REF TO ty_result.
    CREATE DATA output.
    TRY.
        input ?= data.
        IF input IS BOUND. output->* = generate( input->* ). ENDIF.
      CATCH cx_sy_move_cast_error.
        CLEAR input.
    ENDTRY.
    IF input IS NOT BOUND. output->status = 'INVALID_INPUT'. ENDIF.
    CLEAR: receipt, source_error.
    result = VALUE #( name = gc_name tool_call_id = tool_call_id data = output ).
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.
ENDCLASS.
