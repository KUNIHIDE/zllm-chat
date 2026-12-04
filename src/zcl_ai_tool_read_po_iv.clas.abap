CLASS zcl_ai_tool_read_po_iv DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
    CONSTANTS gc_name TYPE string VALUE 'READ_PO_IV'.

    TYPES: BEGIN OF ty_input,
             document_number TYPE string,
             item_number TYPE string,
           END OF ty_input,
           BEGIN OF ty_result,
             status TYPE string,
             message TYPE string,
             client TYPE mandt,
             document_number TYPE ekpo-ebeln,
             item_number TYPE ekpo-ebelp,
             gr_based_iv TYPE string,
             goods_receipt TYPE string,
             history_status TYPE string,
             history_count TYPE i,
             history_truncated TYPE abap_bool,
             net_receipt_quantity TYPE p LENGTH 16 DECIMALS 3,
             order_unit TYPE ekpo-meins,
             last_receipt_posting_date TYPE ekbe-budat,
             observed_date TYPE d,
             observed_time TYPE t,
             chronology_status TYPE string,
           END OF ty_result.

  PRIVATE SECTION.
    CONSTANTS gc_history_limit TYPE i VALUE 100.
    DATA last_result TYPE zif_llm_tool=>tool_result.

    TYPES: BEGIN OF ty_movement,
             vgabe TYPE ekbe-vgabe,
             gjahr TYPE ekbe-gjahr,
             belnr TYPE ekbe-belnr,
             buzei TYPE ekbe-buzei,
             bwart TYPE ekbe-bwart,
             shkzg TYPE ekbe-shkzg,
             menge TYPE ekbe-menge,
             budat TYPE ekbe-budat,
           END OF ty_movement,
           ty_movements TYPE STANDARD TABLE OF ty_movement WITH EMPTY KEY.

    CLASS-METHODS read IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS evaluate_history IMPORTING movements TYPE ty_movements CHANGING result TYPE ty_result.
ENDCLASS.

CLASS zcl_ai_tool_read_po_iv IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE ty_input.
    result-name = gc_name.
    result-type = zif_llm_tool=>type_function.
    result-description = `Check the current GR-based invoice verification flag and effective goods receipt history `
      && `for one exact authorized local purchase order item. The tool has display-only scope. `
      && `Use it only when the user asks to verify a specific purchase order item. `
      && `Current recorded receipts do not establish chronology for an existing invoice or guarantee invoice posting.`.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    APPEND VALUE #( fieldname = 'document_number' description = 'Required exact purchase order number as stated by the user.' )
      TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'item_number' description = 'Required exact purchase order item, one to five digits.' )
      TO result-parameters-descriptions.
  ENDMETHOD.

  METHOD zif_llm_tool~execute.
    DATA output TYPE REF TO ty_result.
    FIELD-SYMBOLS <input> TYPE ty_input.
    CREATE DATA output.
    IF data IS BOUND. ASSIGN data->* TO <input>. ENDIF.
    IF <input> IS ASSIGNED.
      output->* = read( <input> ).
    ELSE.
      output->status = 'INVALID_INPUT'.
      output->message = '请提供准确的采购订单及行项目号。'.
    ENDIF.
    result-name = gc_name.
    result-tool_call_id = tool_call_id.
    result-data = output.
    last_result = result.
  ENDMETHOD.

  METHOD zif_llm_tool~get_result.
    result = last_result.
  ENDMETHOD.

  METHOD read.
    DATA item TYPE zcl_ai_tool_read_bus_text=>ty_purchase_item.
    DATA movements TYPE ty_movements.
    DATA limit TYPE i.
    DATA historical_key TYPE ekpo-ebeln.

    result-gr_based_iv = 'UNKNOWN'.
    result-goods_receipt = 'UNKNOWN'.
    result-chronology_status = 'NOT_CHECKED'.
    TRY.
        zcl_ai_tool_read_bus_text=>authorize_purchase_item(
          EXPORTING document_number = input-document_number item_number = input-item_number
          IMPORTING status = result-status message = result-message item = item ).
        CHECK result-status = 'OK'.

        result-client = sy-mandt.
        result-document_number = item-document_number.
        result-item_number = item-item_number.
        result-order_unit = item-meins.
        CASE item-webre.
          WHEN abap_true. result-gr_based_iv = 'SATISFIED'.
          WHEN space. result-gr_based_iv = 'NOT_SATISFIED'.
        ENDCASE.
        GET TIME.
        result-observed_date = sy-datum.
        result-observed_time = sy-uzeit.

        IF item-pstyp <> '0' OR item-retpo IS NOT INITIAL OR item-loekz IS NOT INITIAL OR item-meins IS INITIAL.
          result-history_status = 'UNSUPPORTED_ITEM'.
          result-message = '已核实当前行设置。该行项目类型或状态不在普通采购收货核对范围内。'.
          RETURN.
        ENDIF.

        limit = gc_history_limit + 1.
        SELECT vgabe gjahr belnr buzei bwart shkzg menge budat FROM ekbe
          INTO TABLE movements UP TO limit ROWS
          WHERE ebeln = item-document_number AND ebelp = item-item_number
            AND ( vgabe = '1' OR bwart <> space )
          ORDER BY PRIMARY KEY.

        " 汇总移出的采购历史可能留在 EKBEH。读完 EKBE 后核对，避免并发汇总致历史残缺。
        SELECT SINGLE ebeln FROM ekbeh INTO historical_key
          WHERE ebeln = item-document_number AND ebelp = item-item_number.
        IF sy-subrc = 0.
          result-history_status = 'HISTORY_AGGREGATED'.
          result-message = '已核实当前行设置。发现已汇总的采购历史，有效收货暂无法核实。'.
          RETURN.
        ENDIF.
        evaluate_history( EXPORTING movements = movements CHANGING result = result ).
      CATCH cx_sy_open_sql_db.
        IF result-document_number IS INITIAL.
          result-status = 'READ_FAILED'.
          result-message = '暂无法核实当前采购订单行项目。'.
        ELSE.
          result-history_status = 'READ_FAILED'.
          result-message = '已核实当前行设置，暂无法读取采购订单收货历史。'.
        ENDIF.
    ENDTRY.
  ENDMETHOD.

  METHOD evaluate_history.
    DATA received TYPE p LENGTH 16 DECIMALS 3.
    DATA reversed TYPE p LENGTH 16 DECIMALS 3.
    DATA returned TYPE p LENGTH 16 DECIMALS 3.
    DATA return_reversed TYPE p LENGTH 16 DECIMALS 3.
    DATA last_receipt TYPE ekbe-budat.

    result-goods_receipt = 'UNKNOWN'.
    result-history_count = lines( movements ).
    IF result-history_count > gc_history_limit.
      result-history_count = gc_history_limit.
      result-history_truncated = abap_true.
      result-history_status = 'HISTORY_LIMIT'.
      result-message = '已核实当前行设置。采购订单收货历史超出上限，有效收货暂无法核实。'.
      RETURN.
    ENDIF.

    " 只对普通 101/102 与其 122/123 退货链按订单单位计算净量。
    " 代用移动类型、汇总行、暂存收货、服务或不一致的符号都保留为未知。
    result-history_status = 'UNSUPPORTED_HISTORY'.
    result-message = '已核实当前行设置。收货历史包含超出普通收货或冲销范围的记录。'.
    LOOP AT movements INTO DATA(movement).
      IF movement-vgabe <> '1' OR movement-gjahr IS INITIAL OR movement-belnr IS INITIAL
        OR movement-buzei IS INITIAL OR movement-menge <= 0 OR movement-budat IS INITIAL.
        RETURN.
      ENDIF.
      CASE movement-bwart.
        WHEN '101'.
          IF movement-shkzg <> 'S'. RETURN. ENDIF.
          received = received + movement-menge.
          IF movement-budat > last_receipt. last_receipt = movement-budat. ENDIF.
        WHEN '102'.
          IF movement-shkzg <> 'H'. RETURN. ENDIF.
          reversed = reversed + movement-menge.
        WHEN '122'.
          IF movement-shkzg <> 'H'. RETURN. ENDIF.
          returned = returned + movement-menge.
        WHEN '123'.
          IF movement-shkzg <> 'S'. RETURN. ENDIF.
          return_reversed = return_reversed + movement-menge.
        WHEN OTHERS.
          RETURN.
      ENDCASE.
    ENDLOOP.

    DATA(net) = received - reversed - returned + return_reversed.
    IF net < 0 OR return_reversed > returned OR reversed > received.
      result-history_status = 'INCONSISTENT_HISTORY'.
      result-message = '冲销或退货与当前可见收货历史不平衡，有效收货暂无法核实。'.
      RETURN.
    ENDIF.

    result-net_receipt_quantity = net.
    result-last_receipt_posting_date = last_receipt.
    result-history_status = 'CURRENT_HISTORY_CHECKED'.
    result-goods_receipt = 'NOT_SATISFIED'.
    result-message = '该行当前可见历史中没有有效收货净量。此检查只针对当前订单行。'.
    IF net > 0.
      result-goods_receipt = 'SATISFIED'.
      result-message = '该行当前可见历史有有效收货净量。此检查未核实任何发票的录入先后。'.
    ENDIF.
  ENDMETHOD.
ENDCLASS.
