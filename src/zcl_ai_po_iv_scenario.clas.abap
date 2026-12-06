CLASS zcl_ai_po_iv_scenario DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CONSTANTS gc_investigation TYPE string VALUE 'PO_IV_CHECK'.
    CONSTANTS gc_item_scope TYPE string VALUE 'KEEP_PO_IV_SCOPE'.
    CONSTANTS gc_inv_scope TYPE string VALUE 'PO_IV_CHECK_SCOPE'.
    CONSTANTS gc_doc_local_policy TYPE string VALUE
      `核对本系统时逐条说明标准条件、ED1 观察和未知项。采购订单行用 READ_PO_IV 和明确的订单与行号。把当前净收货与历史录票先后各写一项。先后未核实时，在表格、正文和结尾始终写历史条件未知；只能判定当前余额，无法判定发票能否过账。`.

    CLASS-METHODS routing RETURNING VALUE(text) TYPE string.
    CLASS-METHODS context RETURNING VALUE(text) TYPE string.
    CLASS-METHODS restriction IMPORTING call TYPE zllm_tool_call question TYPE string
      investigation TYPE string was_called TYPE abap_bool RETURNING VALUE(reason) TYPE string.
    CLASS-METHODS restrict_item IMPORTING call TYPE zllm_tool_call question TYPE string RETURNING VALUE(reason) TYPE string.
    CLASS-METHODS discusses_order IMPORTING question TYPE string RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS receipt IMPORTING message TYPE zllm_msg RETURNING VALUE(text) TYPE string.
ENDCLASS.

CLASS zcl_ai_po_iv_scenario IMPLEMENTATION.
  METHOD routing.
    text = `For a check limited to goods-receipt-based invoice verification on one purchase order item, use PO_IV_CHECK. Set docs_needed=true if asked for standard conditions. `
      && `PO_IV_CHECK covers the item flag, effective current receipts and whether those facts alone prove historical sequence. It does not cover an explicit invoice record investigation, transactions, or additional independent requests. `.
  ENDMETHOD.

  METHOD context.
    text = `用 READ_PO_IV 核对用户明确指定的采购订单行，键缺失则只问缺的键。一次回执后直接说明当前观察和历史时序的证据缺口。`
      && `用户只问当前值时直接答当前值，省略历史及过账限制。读取记录条数包含可能的冲销或退货，无法据此确认实际收货次数。`
      && gc_doc_local_policy.
  ENDMETHOD.

  METHOD restriction.
    IF call-function-name = zcl_ai_tool_read_po_iv=>gc_name.
      IF investigation = gc_investigation AND was_called = abap_true.
        reason = gc_inv_scope.
      ELSE.
        reason = restrict_item( call = call question = question ).
      ENDIF.
    ELSEIF investigation = gc_investigation.
      reason = gc_inv_scope.
    ENDIF.
  ENDMETHOD.

  METHOD restrict_item.
    reason = gc_item_scope.
    CHECK call-function-arguments IS BOUND.
    FIELD-SYMBOLS <query> TYPE any.
    ASSIGN call-function-arguments->* TO <query>.
    CHECK <query> IS ASSIGNED.
    DATA(query_type) = cl_abap_typedescr=>describe_by_data( <query> ).
    CHECK query_type->kind = cl_abap_typedescr=>kind_struct.
    ASSIGN COMPONENT 'DOCUMENT_NUMBER' OF STRUCTURE <query> TO FIELD-SYMBOL(<document>).
    CHECK sy-subrc = 0 AND cl_abap_typedescr=>describe_by_data( <document> )->type_kind = cl_abap_typedescr=>typekind_string.
    ASSIGN COMPONENT 'ITEM_NUMBER' OF STRUCTURE <query> TO FIELD-SYMBOL(<item>).
    CHECK sy-subrc = 0 AND cl_abap_typedescr=>describe_by_data( <item> )->type_kind = cl_abap_typedescr=>typekind_string.
    DATA(text) = question.
    REPLACE ALL OCCURRENCES OF REGEX 'https?://[^[:space:]<>"''`()，。；、！？）】]+' IN text WITH space.
    FIND ALL OCCURRENCES OF REGEX
      '(^|[^A-Za-z0-9])(采购订单编号|采购订单号|采购订单|采购单号|采购单|purchase[[:space:]]+order|PO)[[:space:]：:=#]*(为|是|number)?[[:space:]：:=#]*([0-9]{1,10})([^0-9]|$)'
      IN text IGNORING CASE RESULTS DATA(orders).
    CHECK lines( orders ) = 1.
    DATA(order_match) = orders[ 1 ].
    READ TABLE order_match-submatches INDEX 4 INTO DATA(order_part).
    CHECK sy-subrc = 0 AND order_part-length > 0.
    FIND ALL OCCURRENCES OF REGEX
      '(行项目号|行项目|项目号|项目|行号|item|position)[[:space:]：:=#]*([0-9]{1,5})([^0-9]|$)|第[[:space:]]*([0-9]{1,5})[[:space:]]*(行|项)'
      IN text IGNORING CASE RESULTS DATA(items).
    CHECK lines( items ) = 1.
    DATA(item_match) = items[ 1 ].
    READ TABLE item_match-submatches INDEX 2 INTO DATA(item_part).
    IF sy-subrc <> 0 OR item_part-length <= 0.
      READ TABLE item_match-submatches INDEX 4 INTO item_part.
    ENDIF.
    CHECK sy-subrc = 0 AND item_part-length > 0.

    DATA(document) = substring( val = text off = order_part-offset len = order_part-length ).
    DATA(item) = substring( val = text off = item_part-offset len = item_part-length ).
    DATA(requested_document) = CONV string( <document> ).
    DATA(requested_item) = CONV string( <item> ).
    CHECK requested_document IS NOT INITIAL AND requested_document CO '0123456789'
      AND requested_item IS NOT INITIAL AND requested_item CO '0123456789'.
    SHIFT document LEFT DELETING LEADING '0'.
    SHIFT item LEFT DELETING LEADING '0'.
    SHIFT requested_document LEFT DELETING LEADING '0'.
    SHIFT requested_item LEFT DELETING LEADING '0'.
    CHECK document IS NOT INITIAL AND item IS NOT INITIAL
      AND requested_document = document AND requested_item = item.
    CLEAR reason.
  ENDMETHOD.

  METHOD discusses_order.
    FIND REGEX '采购订单|采购单|purchase[[:space:]]+order|(^|[^A-Za-z0-9])PO[[:space:]]*[0-9]'
      IN question IGNORING CASE.
    result = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD receipt.
    DATA result TYPE zcl_ai_tool_read_po_iv=>ty_result.
    TRY.
        zcl_llm_common=>from_json( EXPORTING json = message-content CHANGING data = result ).
      CATCH cx_root.
        RETURN.
    ENDTRY.
    CHECK result-status IS NOT INITIAL.
    text = |READ_PO_IV { result-status }。{ result-message }|.
    CHECK result-status = 'OK'.
    DATA(flag) = COND string( WHEN result-gr_based_iv = 'SATISFIED' THEN '已勾选'
                              WHEN result-gr_based_iv = 'NOT_SATISFIED' THEN '未勾选' ELSE '未知' ).
    DATA(receipt) = COND string( WHEN result-goods_receipt = 'SATISFIED' THEN '有'
                                 WHEN result-goods_receipt = 'NOT_SATISFIED' THEN '无' ELSE '未知' ).
    text = |{ text } 采购订单 { result-document_number } 行 { result-item_number }（客户端 { result-client }）。|
      && | { result-observed_date DATE = ISO } { result-observed_time TIME = ISO } 观察，基于收货的发票校验标志 { flag }。|
      && | 当前有效收货 { receipt }。订单历史 { result-history_status }。|
      && | 读取 { result-history_count } 条收货相关记录，可能包含冲销或退货。|.
    IF result-history_status = 'CURRENT_HISTORY_CHECKED'.
      text = |{ text } 当前净收货 { result-net_receipt_quantity } { result-order_unit }。|.
      IF result-last_receipt_posting_date IS NOT INITIAL.
        text = |{ text } 最近收货记录过账日 { result-last_receipt_posting_date DATE = ISO }。|.
      ENDIF.
    ENDIF.
    IF result-history_truncated = abap_true.
      text = |{ text } 订单历史有截断。|.
    ENDIF.
    text = |{ text } 该次发票录入前是否已收货：未知。本次未核对该发票的历史时序。|.
  ENDMETHOD.
ENDCLASS.
