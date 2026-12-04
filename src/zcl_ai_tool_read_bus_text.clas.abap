CLASS zcl_ai_tool_read_bus_text DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES zif_llm_tool.
    CONSTANTS gc_name TYPE string VALUE 'READ_BUSINESS_TEXT'.

    TYPES: BEGIN OF ty_log_entry,
             function_name TYPE c LENGTH 30,
             message_type TYPE c LENGTH 30,
             guid TYPE c LENGTH 35,
             log_date TYPE d,
             log_time TYPE t,
             log_stamp TYPE c LENGTH 15,
             sequence TYPE n LENGTH 2,
             return_type TYPE c LENGTH 1,
             return_message TYPE c LENGTH 220,
           END OF ty_log_entry,
           ty_log_entries TYPE STANDARD TABLE OF ty_log_entry WITH EMPTY KEY.

    TYPES: BEGIN OF ty_input,
             source TYPE string,
             document_number TYPE string,
             item_number TYPE string,
             operation_number TYPE string,
             text_object TYPE string,
             text_name TYPE string,
             text_id TYPE string,
             language TYPE string,
             log_key TYPE string,
             log_name TYPE string,
             log_date TYPE string,
             log_stamp TYPE string,
           END OF ty_input,
           BEGIN OF ty_line,
             format_code TYPE tline-tdformat,
             text TYPE string,
           END OF ty_line,
           ty_lines TYPE STANDARD TABLE OF ty_line WITH EMPTY KEY,
           BEGIN OF ty_text,
             text_id TYPE string,
             title TYPE string,
             language TYPE string,
             status TYPE string,
             lines TYPE ty_lines,
             truncated TYPE abap_bool,
           END OF ty_text,
           BEGIN OF ty_result,
             status TYPE string,
             message TYPE string,
             source TYPE string,
             client TYPE mandt,
             document_number TYPE string,
             item_number TYPE string,
             operation_number TYPE string,
             text_object TYPE string,
             text_name TYPE string,
             log_key TYPE string,
             texts TYPE STANDARD TABLE OF ty_text WITH EMPTY KEY,
             log_entries TYPE ty_log_entries,
             truncated TYPE abap_bool,
           END OF ty_result.

    TYPES: BEGIN OF ty_purchase_item,
             document_number TYPE ekpo-ebeln,
             item_number TYPE ekpo-ebelp,
             werks TYPE ekpo-werks,
             webre TYPE ekpo-webre,
             loekz TYPE ekpo-loekz,
             pstyp TYPE ekpo-pstyp,
             retpo TYPE ekpo-retpo,
             meins TYPE ekpo-meins,
           END OF ty_purchase_item.
    CLASS-METHODS authorize_purchase_item
      IMPORTING document_number TYPE string item_number TYPE string
      EXPORTING status TYPE string message TYPE string item TYPE ty_purchase_item.

  PRIVATE SECTION.
    TYPES: BEGIN OF ty_sapscript_key,
             object TYPE thead-tdobject,
             name TYPE thead-tdname,
             id TYPE thead-tdid,
           END OF ty_sapscript_key.

    CONSTANTS gc_text_limit TYPE i VALUE 12.
    CONSTANTS gc_line_limit TYPE i VALUE 200.
    CONSTANTS gc_char_limit TYPE i VALUE 20000.

    DATA last_result TYPE zif_llm_tool=>tool_result.
    CLASS-METHODS read IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS resolve_technical IMPORTING request TYPE ty_input CHANGING key TYPE ty_sapscript_key result TYPE ty_result.
    CLASS-METHODS resolve_sales IMPORTING request TYPE ty_input CHANGING key TYPE ty_sapscript_key result TYPE ty_result.
    CLASS-METHODS resolve_purchase IMPORTING request TYPE ty_input
      CHANGING key TYPE ty_sapscript_key result TYPE ty_result details TYPE ty_purchase_item OPTIONAL.
    CLASS-METHODS authority_available IMPORTING auth_object TYPE xuobject transaction TYPE tstc-tcode
                                      RETURNING VALUE(result) TYPE abap_bool.
    CLASS-METHODS resolve_production IMPORTING request TYPE ty_input
                                               routing_key TYPE afko-aufpl OPTIONAL
                                               operation_counter TYPE afvc-aplzl OPTIONAL
                                     CHANGING key TYPE ty_sapscript_key result TYPE ty_result.
    CLASS-METHODS read_log IMPORTING request TYPE ty_input CHANGING result TYPE ty_result.
    CLASS-METHODS read_sapscript IMPORTING key TYPE ty_sapscript_key language_filter TYPE string
                                CHANGING result TYPE ty_result.
ENDCLASS.

CLASS zcl_ai_tool_read_bus_text IMPLEMENTATION.
  METHOD zif_llm_tool~get_tool_details.
    DATA input TYPE ty_input.
    result-name = gc_name.
    result-type = zif_llm_tool=>type_function.
    result-description = `Read authorized SAP long text by business key or supported SAPscript technical key, or read interface log messages.`.
    result-parameters-data_desc ?= cl_abap_typedescr=>describe_by_data( input ).
    APPEND VALUE #( fieldname = 'source' description = 'SALES_ORDER, PURCHASE_ORDER, PRODUCTION_ORDER, SAP_TEXT, ZCOMLOG or ZSRMLOG.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'document_number' description = 'Exact sales, purchase or production order number as a string.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'item_number' description = 'Exact sales or purchase order item as a string. Empty reads the header.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'operation_number' description = 'Exact production operation number as a string, or empty.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'text_object' description = 'SAPscript TDOBJECT for SAP_TEXT. Supported objects: VBBK, VBBP, EKKO, EKPO and AUFK.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'text_name' description = 'Exact SAPscript TDNAME for SAP_TEXT. Preserve leading zeroes and all embedded characters.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'text_id' description = 'Exact SAP text type ID, or empty to read stored text types.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'language'
      description = 'Send the requested language even for an existence check. Use ZH for Chinese or EN for English. SAP internal keys are case-sensitive. Leave empty only when no language is specified.' )
      TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'log_key' description = 'Exact GUID with log_name, or empty when using log_date and log_stamp.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'log_name' description = 'Exact log function name required with GUID or with date and timestamp.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'log_date' description = 'Exact log date as YYYYMMDD when searching by interface and timestamp.' ) TO result-parameters-descriptions.
    APPEND VALUE #( fieldname = 'log_stamp' description = 'Exact stored timestamp, e.g. HH:MM:SS,ffffff. Preserve punctuation and leading zeros.' ) TO result-parameters-descriptions.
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
      output->message = '请指定文本来源和准确的业务键。'.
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
    DATA(request) = input.
    request-source = to_upper( condense( request-source ) ).
    request-document_number = condense( request-document_number ).
    request-item_number = condense( request-item_number ).
    request-operation_number = condense( request-operation_number ).
    request-text_object = to_upper( condense( request-text_object ) ).
    request-text_id = to_upper( condense( request-text_id ) ).
    request-language = condense( request-language ).
    IF strlen( request-language ) = 2.
      request-language = to_upper( request-language ).
    ENDIF.
    request-log_key = condense( request-log_key ).
    request-log_name = to_upper( condense( request-log_name ) ).
    request-log_date = condense( request-log_date ).
    request-log_stamp = condense( request-log_stamp ).
    result = VALUE #( source = request-source client = sy-mandt status = 'INVALID_INPUT' ).

    DATA(has_business_key) = boolc( request-document_number IS NOT INITIAL OR request-item_number IS NOT INITIAL
                                     OR request-operation_number IS NOT INITIAL ).
    DATA(has_technical_key) = boolc( request-text_object IS NOT INITIAL OR request-text_name IS NOT INITIAL ).
    IF request-source = 'ZCOMLOG' OR request-source = 'ZSRMLOG'.
      IF has_business_key = abap_true OR has_technical_key = abap_true
        OR request-text_id IS NOT INITIAL OR request-language IS NOT INITIAL.
        result-message = '请按事务提供准确的日志键。'.
        RETURN.
      ENDIF.
      read_log( EXPORTING request = request CHANGING result = result ).
      RETURN.
    ENDIF.

    IF request-log_key IS NOT INITIAL OR request-log_name IS NOT INITIAL
       OR request-log_date IS NOT INITIAL OR request-log_stamp IS NOT INITIAL
       OR strlen( request-text_id ) > 4 OR strlen( request-language ) > 2.
      result-message = '请提供文本键，文本类型用 SAP 文本 ID，语言用 SAP 或两位 ISO 代码。'.
      RETURN.
    ENDIF.
    DATA key TYPE ty_sapscript_key.
    CASE request-source.
      WHEN 'SAP_TEXT'.
        IF has_business_key = abap_true OR request-text_object IS INITIAL OR request-text_name IS INITIAL.
          result-message = '请提供完整的 SAP 文本对象和技术名称，订单和日志参数留空。'.
          RETURN.
        ENDIF.
        resolve_technical( EXPORTING request = request CHANGING key = key result = result ).
      WHEN 'SALES_ORDER' OR 'PURCHASE_ORDER' OR 'PRODUCTION_ORDER'.
        IF has_technical_key = abap_true OR request-document_number IS INITIAL
           OR ( request-operation_number IS NOT INITIAL AND ( request-source <> 'PRODUCTION_ORDER' OR request-item_number IS NOT INITIAL ) ).
          result-message = '请提供准确的订单号；按业务键读取时，文本对象和技术名称留空。'.
          RETURN.
        ENDIF.
        CASE request-source.
          WHEN 'SALES_ORDER'. resolve_sales( EXPORTING request = request CHANGING key = key result = result ).
          WHEN 'PURCHASE_ORDER'. resolve_purchase( EXPORTING request = request CHANGING key = key result = result ).
          WHEN 'PRODUCTION_ORDER'. resolve_production( EXPORTING request = request CHANGING key = key result = result ).
        ENDCASE.
      WHEN OTHERS.
        result-message = '请选择 SAP 技术键、销售订单、采购订单、生产订单、ZCOMLOG 或 ZSRMLOG。'.
    ENDCASE.
    IF key IS NOT INITIAL.
      result-text_object = key-object.
      result-text_name = key-name.
      CLEAR: result-status, result-message.
      read_sapscript( EXPORTING key = key language_filter = request-language CHANGING result = result ).
    ENDIF.
  ENDMETHOD.

  METHOD resolve_technical.
    DATA(business) = request.
    DATA(name) = request-text_name.
    DATA(name_length) = strlen( name ).
    result-message = '文本技术名称与该文本对象的完整键格式不符。'.
    CASE request-text_object.
      WHEN 'VBBK'.
        CHECK name_length = 10.
        business-document_number = name.
        resolve_sales( EXPORTING request = business CHANGING key = key result = result ).
      WHEN 'VBBP'.
        CHECK name_length = 16.
        business-document_number = name(10).
        business-item_number = name+10(6).
        resolve_sales( EXPORTING request = business CHANGING key = key result = result ).
      WHEN 'EKKO'.
        CHECK name_length = 10.
        business-document_number = name.
        resolve_purchase( EXPORTING request = business CHANGING key = key result = result ).
      WHEN 'EKPO'.
        CHECK name_length = 15.
        business-document_number = name(10).
        business-item_number = name+10(5).
        resolve_purchase( EXPORTING request = business CHANGING key = key result = result ).
      WHEN 'AUFK'.
        CHECK name_length = 15 OR name_length = 21.
        IF name(3) <> sy-mandt.
          result-message = '文本技术名称中的客户端必须与当前 SAP 客户端一致。'.
          RETURN.
        ENDIF.
        IF name_length = 15.
          business-document_number = name+3(12).
          resolve_production( EXPORTING request = business CHANGING key = key result = result ).
        ELSE.
          DATA(route) = name+3(10).
          DATA(counter) = name+13(8).
          CHECK route CO '0123456789' AND counter CO '0123456789'.
          DATA routing_key TYPE afko-aufpl.
          DATA operation_counter TYPE afvc-aplzl.
          routing_key = route.
          operation_counter = counter.
          CHECK routing_key IS NOT INITIAL AND operation_counter IS NOT INITIAL.
          resolve_production( EXPORTING request = business routing_key = routing_key operation_counter = operation_counter
                              CHANGING key = key result = result ).
        ENDIF.
      WHEN OTHERS.
        result-status = 'UNSUPPORTED_TEXT_OBJECT'.
        result-message = '当前技术键入口支持 VBBK、VBBP、EKKO、EKPO 和 AUFK 的已验证订单文本。'.
        RETURN.
    ENDCASE.
    IF key IS NOT INITIAL AND ( key-object <> request-text_object OR CONV string( key-name ) <> name ).
      CLEAR: key, result-document_number, result-item_number, result-operation_number.
      result-status = 'INVALID_INPUT'.
      result-message = '请使用 SAP 保存的准确技术名称，保留前导零及原有字符。'.
    ENDIF.
  ENDMETHOD.

  METHOD resolve_sales.
    DATA(order_input) = to_upper( request-document_number ).
    FIND REGEX '^[A-Z0-9]{1,10}$' IN order_input.
    IF sy-subrc <> 0.
      result-message = '请提供 1 到 10 位字母或数字的准确销售订单号。'.
      RETURN.
    ENDIF.
    DATA item TYPE vbap-posnr.
    IF request-item_number IS NOT INITIAL.
      FIND REGEX '^[0-9]{1,6}$' IN request-item_number.
      IF sy-subrc <> 0.
        result-message = '销售订单行项目号须为 1 到 6 位数字。'.
        RETURN.
      ENDIF.
      item = request-item_number.
      IF item IS INITIAL.
        result-message = '销售订单行项目号必须大于零。'.
        RETURN.
      ENDIF.
    ENDIF.
    DATA order_number TYPE vbak-vbeln.
    CALL FUNCTION 'CONVERSION_EXIT_ALPHA_INPUT'
      EXPORTING input = order_input IMPORTING output = order_number EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0 OR order_number IS INITIAL.
      result-message = '无法转换销售订单号，请提供准确的订单号。'.
      RETURN.
    ENDIF.

    result-status = 'NO_AUTHORITY'.
    result-message = '当前账号没有 VA03 显示权限，或系统显示授权检查无法核实。'.
    " 明确检查事务启动权限，同时保留 SAP 的事务可执行性和启动检查。
    CHECK authority_available( auth_object = 'S_TCODE' transaction = 'VA03' ) = abap_true.
    AUTHORITY-CHECK OBJECT 'S_TCODE' ID 'TCD' FIELD 'VA03'.
    CHECK sy-subrc = 0.
    CALL FUNCTION 'AUTHORITY_CHECK_TCODE' EXPORTING tcode = 'VA03' EXCEPTIONS ok = 0 not_ok = 1 OTHERS = 2.
    CHECK sy-subrc = 0 AND authority_available( auth_object = 'V_VBAK_AAT' transaction = 'VA03' ) = abap_true
      AND authority_available( auth_object = 'V_VBAK_VKO' transaction = 'VA03' ) = abap_true.

    " VA03 标准订单显示核对该凭证的订单类型及完整销售范围，后续文本读取沿用相同边界。
    result-status = 'NOT_FOUND'.
    result-message = '在当前账号可显示的销售订单中未找到此业务键。'.
    DATA: doc_type TYPE vbak-auart, sales_org TYPE vbak-vkorg, channel TYPE vbak-vtweg, division TYPE vbak-spart.
    SELECT SINGLE auart vkorg vtweg spart FROM vbak INTO (doc_type, sales_org, channel, division)
      WHERE vbeln = order_number AND vbtyp = 'C'.
    CHECK sy-subrc = 0 AND doc_type IS NOT INITIAL AND sales_org IS NOT INITIAL
      AND channel IS NOT INITIAL AND division IS NOT INITIAL.
    AUTHORITY-CHECK OBJECT 'V_VBAK_VKO' ID 'VKORG' FIELD sales_org ID 'VTWEG' FIELD channel
      ID 'SPART' FIELD division ID 'ACTVT' FIELD '03'.
    CHECK sy-subrc = 0.
    AUTHORITY-CHECK OBJECT 'V_VBAK_AAT' ID 'AUART' FIELD doc_type ID 'ACTVT' FIELD '03'.
    CHECK sy-subrc = 0.

    IF item IS NOT INITIAL.
      DATA confirmed_item TYPE vbap-posnr.
      SELECT SINGLE posnr FROM vbap INTO confirmed_item WHERE vbeln = order_number AND posnr = item.
      CHECK sy-subrc = 0.
      key-object = 'VBBP'.
      key-name = |{ order_number }{ confirmed_item }|.
      result-item_number = confirmed_item.
    ELSE.
      key-object = 'VBBK'.
      key-name = order_number.
    ENDIF.
    key-id = request-text_id.
    result-document_number = order_number.
  ENDMETHOD.

  METHOD authorize_purchase_item.
    CLEAR: item, status, message.
    status = 'INVALID_INPUT'.
    message = '请提供准确的采购订单及行项目号。'.
    CHECK item_number IS NOT INITIAL.

    DATA key TYPE ty_sapscript_key.
    DATA(resolved) = VALUE ty_result( status = status ).
    resolve_purchase( EXPORTING request = VALUE #( document_number = document_number item_number = item_number )
      CHANGING key = key result = resolved details = item ).
    status = resolved-status.
    message = resolved-message.
    IF key-object = 'EKPO' AND item-werks IS NOT INITIAL.
      status = 'OK'.
      CLEAR message.
    ELSE.
      CLEAR item.
    ENDIF.
  ENDMETHOD.

  METHOD resolve_purchase.
    DATA(order_input) = to_upper( request-document_number ).
    FIND REGEX '^[A-Z0-9]{1,10}$' IN order_input.
    IF sy-subrc <> 0.
      result-message = '请提供 1 到 10 位字母或数字的准确采购订单号。'.
      RETURN.
    ENDIF.
    DATA item TYPE ekpo-ebelp.
    IF request-item_number IS NOT INITIAL.
      FIND REGEX '^[0-9]{1,5}$' IN request-item_number.
      IF sy-subrc <> 0.
        result-message = '采购订单行项目号须为 1 到 5 位数字。'.
        RETURN.
      ENDIF.
      item = request-item_number.
      IF item IS INITIAL.
        result-message = '采购订单行项目号必须大于零。'.
        RETURN.
      ENDIF.
    ENDIF.
    DATA order_number TYPE ekko-ebeln.
    CALL FUNCTION 'CONVERSION_EXIT_ALPHA_INPUT'
      EXPORTING input = order_input IMPORTING output = order_number EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0 OR order_number IS INITIAL.
      result-message = '无法转换采购订单号，请提供准确的订单号。'.
      RETURN.
    ENDIF.

    result-status = 'NO_AUTHORITY'.
    result-message = '当前账号没有 ME23N 显示权限，或系统显示授权检查无法核实。'.
    CHECK authority_available( auth_object = 'S_TCODE' transaction = 'ME23N' ) = abap_true
      AND authority_available( auth_object = 'M_BEST_BSA' transaction = 'ME23N' ) = abap_true
      AND authority_available( auth_object = 'M_BEST_EKO' transaction = 'ME23N' ) = abap_true
      AND authority_available( auth_object = 'M_BEST_EKG' transaction = 'ME23N' ) = abap_true
      AND authority_available( auth_object = 'M_BEST_WRK' transaction = 'ME23N' ) = abap_true.
    AUTHORITY-CHECK OBJECT 'S_TCODE' ID 'TCD' FIELD 'ME23N'.
    CHECK sy-subrc = 0.
    CALL FUNCTION 'AUTHORITY_CHECK_TCODE' EXPORTING tcode = 'ME23N' EXCEPTIONS ok = 0 not_ok = 1 OTHERS = 2.
    CHECK sy-subrc = 0.

    result-status = 'NOT_FOUND'.
    result-message = '在当前账号可显示的采购订单中未找到此业务键。'.
    DATA: doc_type TYPE ekko-bsart, purchasing_org TYPE ekko-ekorg, purchasing_group TYPE ekko-ekgrp.
    SELECT SINGLE bsart ekorg ekgrp FROM ekko INTO (doc_type, purchasing_org, purchasing_group)
      WHERE ebeln = order_number AND bstyp = 'F'.
    CHECK sy-subrc = 0 AND doc_type IS NOT INITIAL AND purchasing_org IS NOT INITIAL
      AND purchasing_group IS NOT INITIAL.
    AUTHORITY-CHECK OBJECT 'M_BEST_BSA' ID 'BSART' FIELD doc_type ID 'ACTVT' FIELD '03'.
    CHECK sy-subrc = 0.
    AUTHORITY-CHECK OBJECT 'M_BEST_EKO' ID 'EKORG' FIELD purchasing_org ID 'ACTVT' FIELD '03'.
    CHECK sy-subrc = 0.
    AUTHORITY-CHECK OBJECT 'M_BEST_EKG' ID 'EKGRP' FIELD purchasing_group ID 'ACTVT' FIELD '03'.
    CHECK sy-subrc = 0.

    " 工具按当前订单的实际业务范围检查工厂，抬头要求所有非空行工厂获准。
    DATA plants TYPE SORTED TABLE OF ekpo-werks WITH UNIQUE KEY table_line.
    DATA plant TYPE ekpo-werks.
    DATA selected TYPE ty_purchase_item.
    IF item IS INITIAL.
      SELECT DISTINCT werks FROM ekpo INTO TABLE plants WHERE ebeln = order_number AND werks <> space.
    ELSE.
      IF details IS SUPPLIED.
        SELECT SINGLE werks webre loekz pstyp retpo meins FROM ekpo INTO CORRESPONDING FIELDS OF selected
          WHERE ebeln = order_number AND ebelp = item.
        CHECK sy-subrc = 0.
        plant = selected-werks.
      ELSE.
        SELECT SINGLE werks FROM ekpo INTO plant WHERE ebeln = order_number AND ebelp = item.
        CHECK sy-subrc = 0.
      ENDIF.
      IF plant IS NOT INITIAL. INSERT plant INTO TABLE plants. ENDIF.
    ENDIF.
    LOOP AT plants INTO plant.
      AUTHORITY-CHECK OBJECT 'M_BEST_WRK' ID 'WERKS' FIELD plant ID 'ACTVT' FIELD '03'.
      IF sy-subrc <> 0. RETURN. ENDIF.
    ENDLOOP.

    IF item IS NOT INITIAL.
      key-object = 'EKPO'.
      key-name = |{ order_number }{ item }|.
      result-item_number = item.
      IF details IS SUPPLIED.
        selected-document_number = order_number.
        selected-item_number = item.
        details = selected.
      ENDIF.
    ELSE.
      key-object = 'EKKO'.
      key-name = order_number.
    ENDIF.
    key-id = request-text_id.
    result-document_number = order_number.
  ENDMETHOD.

  METHOD authority_available.
    DATA known_object TYPE xuobject.
    SELECT SINGLE objct FROM tobj INTO known_object WHERE objct = auth_object.
    CHECK sy-subrc = 0.
    SELECT SINGLE objct FROM tobj_off INTO known_object WHERE objct = auth_object.
    CHECK sy-subrc <> 0.

    " 拒绝使用已被关闭的授权检查。核对业务事务及助手当前入口的检查标记。
    DATA transactions TYPE SORTED TABLE OF tstc-tcode WITH UNIQUE KEY table_line.
    INSERT transaction INTO TABLE transactions.
    DATA(app_tcode) = zcl_ai_chat_async_pipe=>effective_tcode( ).
    IF app_tcode IS NOT INITIAL. INSERT app_tcode INTO TABLE transactions. ENDIF.
    LOOP AT transactions INTO DATA(transaction_code).
      DATA check_flag TYPE usobx_c-okflag.
      CLEAR check_flag.
      SELECT SINGLE okflag FROM usobx_c INTO check_flag
        WHERE name = transaction_code AND type = 'TR' AND object = auth_object.
      IF sy-subrc <> 0 OR check_flag IS INITIAL OR check_flag = 'U'.
        SELECT SINGLE okflag FROM usobx INTO check_flag
          WHERE name = transaction_code AND type = 'TR' AND object = auth_object.
      ENDIF.
      IF check_flag = 'N'. RETURN. ENDIF.
    ENDLOOP.
    result = abap_true.
  ENDMETHOD.

  METHOD resolve_production.
    IF request-item_number IS NOT INITIAL OR request-text_id = 'POSN'.
      result-status = 'UNSUPPORTED_TEXT_LEVEL'.
      result-message = '当前支持生产订单抬头和工序长文本。生产订单项目长文本的标准读取路径尚未核实。'.
      RETURN.
    ENDIF.

    DATA(order_input) = to_upper( request-document_number ).
    IF routing_key IS INITIAL AND ( order_input IS INITIAL OR strlen( order_input ) > 12
       OR order_input CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789' ).
      result-message = '请输入准确的生产订单号。'.
      RETURN.
    ENDIF.
    DATA operation TYPE afvc-vornr.
    DATA selected_id TYPE thead-tdid VALUE 'KOPF'.
    IF operation_counter IS NOT INITIAL.
      selected_id = 'AVOT'.
    ENDIF.
    IF request-operation_number IS NOT INITIAL.
      DATA(operation_input) = to_upper( request-operation_number ).
      IF strlen( operation_input ) > 4 OR operation_input CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'.
        result-message = '请输入 CO03 中显示的准确工序编号。'.
        RETURN.
      ENDIF.
      IF operation_input CO '0123456789' AND strlen( operation_input ) < 4.
        operation_input = repeat( val = '0' occ = 4 - strlen( operation_input ) ) && operation_input.
      ENDIF.
      operation = operation_input.
      selected_id = 'AVOT'.
    ENDIF.
    IF request-text_id IS NOT INITIAL AND request-text_id <> selected_id.
      result-message = '抬头长文本使用 KOPF，工序长文本使用 AVOT 并需要工序编号。'.
      RETURN.
    ENDIF.

    result-status = 'NO_AUTHORITY'.
    result-message = '当前账号没有 CO03 显示权限，或标准显示授权检查无法核实。'.
    CHECK authority_available( auth_object = 'S_TCODE' transaction = 'CO03' ) = abap_true
      AND authority_available( auth_object = 'C_AFKO_ATY' transaction = 'CO03' ) = abap_true
      AND authority_available( auth_object = 'C_AFKO_AWK' transaction = 'CO03' ) = abap_true
      AND authority_available( auth_object = 'C_AFKO_AWA' transaction = 'CO03' ) = abap_true.
    AUTHORITY-CHECK OBJECT 'S_TCODE' ID 'TCD' FIELD 'CO03'.
    CHECK sy-subrc = 0.
    CALL FUNCTION 'AUTHORITY_CHECK_TCODE' EXPORTING tcode = 'CO03' EXCEPTIONS ok = 0 not_ok = 1 OTHERS = 2.
    IF sy-subrc <> 0.
      result-status = 'NO_AUTHORITY'. result-message = '当前账号没有 CO03 显示权限。'.
      RETURN.
    ENDIF.

    TYPES: BEGIN OF ty_order,
             number TYPE caufv-aufnr,
             category TYPE caufv-autyp,
             order_type TYPE caufv-auart,
             plant TYPE caufv-werks,
             routing TYPE caufv-aufpl,
           END OF ty_order.
    DATA order TYPE ty_order.
    result-status = 'NOT_FOUND'.
    result-message = '未找到当前可显示的生产订单。'.
    IF routing_key IS INITIAL.
      DATA order_no TYPE aufnr.
      CALL FUNCTION 'CONVERSION_EXIT_ALPHA_INPUT' EXPORTING input = order_input IMPORTING output = order_no.
      SELECT SINGLE aufnr autyp auart werks aufpl FROM caufv INTO order WHERE aufnr = order_no AND autyp = '10'.
      CHECK sy-subrc = 0.
    ELSE.
      " 技术键按工序内部号读取。工艺路线必须能唯一回查当前客户端内的生产订单。
      DATA orders TYPE STANDARD TABLE OF ty_order WITH EMPTY KEY.
      SELECT aufnr autyp auart werks aufpl FROM caufv INTO TABLE orders UP TO 2 ROWS
        WHERE aufpl = routing_key AND autyp = '10'.
      CHECK lines( orders ) = 1.
      order = orders[ 1 ].
    ENDIF.
    " CO03 通过标准订单鉴权函数校验显示活动和订单的类别、类型、工厂。
    CALL FUNCTION 'CO_ZF_AUTHORITY_CHECK'
      EXPORTING i_autyp = order-category i_auart = order-order_type i_werks = order-plant i_aktyp = '03' i_trtyp = 'A'
                i_chk_cat_act = abap_true i_chk_plant_typ = abap_true
      EXCEPTIONS no_auth_cat_act = 1 no_auth_type_plant = 2 no_auth_cat_typ_plant_act = 3
                 incorrect_parameters = 4 OTHERS = 5.
    CHECK sy-subrc = 0.
    DATA name TYPE thead-tdname.
    IF operation_counter IS NOT INITIAL.
      SELECT SINGLE vornr FROM afvc INTO operation WHERE aufpl = order-routing AND aplzl = operation_counter.
      IF sy-subrc <> 0.
        result-message = '此生产订单中未找到该工序技术键。'.
        RETURN.
      ENDIF.
      CONCATENATE sy-mandt order-routing operation_counter INTO name.
    ELSEIF operation IS INITIAL.
      CONCATENATE sy-mandt order-number INTO name.
    ELSE.
      " 工序编号可能在不同顺序中重复，必须唯一映射到订单工艺线路的内部计数器。
      DATA counters TYPE STANDARD TABLE OF afvc-aplzl WITH EMPTY KEY.
      IF order-routing IS NOT INITIAL.
        SELECT aplzl FROM afvc INTO TABLE counters UP TO 2 ROWS WHERE aufpl = order-routing AND vornr = operation.
      ENDIF.
      CASE lines( counters ).
        WHEN 0.
          result-status = 'NOT_FOUND'. result-message = '此生产订单中未找到该工序编号。'.
          RETURN.
        WHEN 1.
          DATA(counter) = counters[ 1 ].
          CONCATENATE sy-mandt order-routing counter INTO name.
        WHEN OTHERS.
          result-status = 'AMBIGUOUS_OPERATION'.
          result-message = '该工序编号在订单内对应多个工序，需先核实工序顺序。'.
          RETURN.
      ENDCASE.
    ENDIF.
    result-document_number = order-number.
    result-operation_number = operation.
    key = VALUE #( object = 'AUFK' name = name id = selected_id ).
  ENDMETHOD.

  METHOD read_log.
    DATA table_name TYPE tabname.
    DATA transaction TYPE tstc-tcode.
    DATA date_value TYPE d.
    DATA checked_table TYPE tabname.
    DATA function_name TYPE rs38l_fnam.
    DATA date_filter TYPE RANGE OF sy-datum.
    DATA stamp_value TYPE c LENGTH 15.
    DATA stamp_filter LIKE RANGE OF stamp_value.
    DATA exact_guid TYPE c LENGTH 35.
    DATA exact_guids LIKE RANGE OF exact_guid.
    DATA row_criteria TYPE vimty_oc_type.
    DATA entries TYPE ty_log_entries.

    CASE request-source.
      WHEN 'ZCOMLOG'. table_name = 'ZTCOM_LOG'.
      WHEN 'ZSRMLOG'. table_name = 'ZTCOM_SRM_LOG'.
      WHEN OTHERS. RETURN.
    ENDCASE.
    transaction = request-source.
    result-message = '请输入完整的函数名，并提供日志 GUID 或日期（YYYYMMDD）与日志时间戳。'.
    FIND REGEX '^[A-Z0-9_/$]{1,30}$' IN request-log_name.
    CHECK sy-subrc = 0.
    function_name = request-log_name.
    IF request-log_key IS NOT INITIAL.
      CHECK request-log_date IS INITIAL AND request-log_stamp IS INITIAL.
      FIND REGEX '^[A-Za-z0-9_./-]{1,35}$' IN request-log_key.
      CHECK sy-subrc = 0.
      exact_guid = request-log_key.
      exact_guids = VALUE #( ( sign = 'I' option = 'EQ' low = exact_guid ) ).
    ELSE.
      FIND REGEX '^[0-9]{8}$' IN request-log_date.
      CHECK sy-subrc = 0.
      " 日志表实际使用逗号分隔秒和微秒，按存储值绑定，不重写标点。
      FIND REGEX '^[A-Za-z0-9_.,:/+-]{1,15}$' IN request-log_stamp.
      CHECK sy-subrc = 0.
      date_value = request-log_date.
      CALL FUNCTION 'DATE_CHECK_PLAUSIBILITY'
        EXPORTING date = date_value
        EXCEPTIONS plausibility_check_failed = 1 OTHERS = 2.
      CHECK sy-subrc = 0.
      date_filter = VALUE #( ( sign = 'I' option = 'EQ' low = date_value ) ).
      stamp_value = request-log_stamp.
      stamp_filter = VALUE #( ( sign = 'I' option = 'EQ' low = stamp_value ) ).
    ENDIF.

    result-status = 'AUTH_CHECK_UNAVAILABLE'.
    result-message = '无法确认日志事务及表显示权限检查处于有效状态。'.
    CHECK authority_available( auth_object = 'S_TCODE' transaction = transaction ) = abap_true
      AND authority_available( auth_object = 'S_TABU_DIS' transaction = transaction ) = abap_true
      AND authority_available( auth_object = 'S_TABU_NAM' transaction = transaction ) = abap_true
      AND authority_available( auth_object = 'S_TABU_LIN' transaction = transaction ) = abap_true.
    AUTHORITY-CHECK OBJECT 'S_TCODE' ID 'TCD' FIELD transaction.
    IF sy-subrc <> 0.
      result-status = 'NO_AUTHORITY'.
      result-message = '当前 SAP 账号没有对应日志事务的访问权限。'.
      RETURN.
    ENDIF.

    " 限定当前客户端的透明表，避免目标系统中不同对象类型或跨客户端读取。
    SELECT SINGLE tabname INTO checked_table FROM dd02l
      WHERE tabname = table_name AND as4local = 'A' AND as4vers = '0000' AND tabclass = 'TRANSP' AND clidep = 'X'.
    IF sy-subrc <> 0.
      result-status = 'SOURCE_UNAVAILABLE'.
      result-message = '当前系统缺少受支持的活动日志表。'.
      RETURN.
    ENDIF.
    CALL FUNCTION 'VIEW_AUTHORITY_CHECK'
      EXPORTING view_action = 'S' view_name = table_name
      CHANGING org_crit_inst = row_criteria
      EXCEPTIONS no_authority = 1 no_clientindependent_authority = 1
        no_linedependent_authority = 1 OTHERS = 2.
    CASE sy-subrc.
      WHEN 1.
        result-status = 'NO_AUTHORITY'.
        result-message = '当前 SAP 账号没有对应日志表的显示权限。'.
        RETURN.
      WHEN 0.
        IF row_criteria IS BOUND.
          result-status = 'ROW_SCOPE_UNSUPPORTED'.
          result-message = '日志表限制按组织条件查看，当前无法安全应用该限制。'.
          RETURN.
        ENDIF.
      WHEN OTHERS.
        RETURN.
    ENDCASE.

    DATA(fetch_limit) = gc_text_limit + 1.
    TRY.
        " 仅返回日志列表可见的状态字段。分片和参数会重复展示字段，合并相同状态记录。
        SELECT DISTINCT name mestyp guid erdat erzet stamp indx rtype rtmsg
          INTO TABLE entries FROM (table_name) UP TO fetch_limit ROWS
          WHERE relid = 'FL' AND srtf2 = 0 AND guid IN exact_guids
            AND name = function_name AND erdat IN date_filter AND stamp IN stamp_filter
          ORDER BY erdat DESCENDING stamp DESCENDING name mestyp guid indx erzet rtype rtmsg.
      CATCH cx_sy_dynamic_osql_error cx_sy_open_sql_db.
        result-status = 'SOURCE_UNAVAILABLE'.
        result-message = '当前日志表结构或数据库查询不可用。'.
        RETURN.
    ENDTRY.

    result-log_key = request-log_key.
    IF entries IS INITIAL.
      result-status = 'NOT_FOUND'.
      result-message = '当前客户端未找到与该准确日志键匹配的记录。'.
      RETURN.
    ENDIF.
    IF lines( entries ) > gc_text_limit.
      result-truncated = abap_true.
      DELETE entries INDEX fetch_limit.
    ENDIF.
    result-log_entries = entries.
    result-status = 'OK'.
    result-message = '已读取日志列表中的返回类型和返回消息。'.
  ENDMETHOD.


  METHOD read_sapscript.
    TYPES: BEGIN OF ty_key,
             tdid TYPE thead-tdid,
             tdspras TYPE thead-tdspras,
           END OF ty_key.
    DATA keys TYPE STANDARD TABLE OF ty_key WITH EMPTY KEY.
    DATA ids TYPE RANGE OF thead-tdid.
    DATA languages TYPE RANGE OF thead-tdspras.
    DATA language TYPE t002-spras.
    IF key-id IS NOT INITIAL.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = key-id ) TO ids.
    ENDIF.
    CASE strlen( language_filter ).
      WHEN 1.
        SELECT SINGLE spras FROM t002 INTO language WHERE spras = language_filter.
      WHEN 2.
        SELECT SINGLE spras FROM t002 INTO language WHERE laiso = language_filter.
    ENDCASE.
    IF language_filter IS NOT INITIAL.
      IF language IS INITIAL.
        result-status = 'INVALID_INPUT'.
        result-message = '无法识别指定的文本语言。'.
        RETURN.
      ENDIF.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = language ) TO languages.
    ENDIF.

    " 这里只接收已通过业务授权并规范化的键，枚举该精确键下实际存储的文本。
    DATA(fetch_limit) = gc_text_limit + 1.
    SELECT tdid tdspras FROM stxh INTO TABLE keys UP TO fetch_limit ROWS
      WHERE tdobject = key-object AND tdname = key-name AND tdid IN ids AND tdspras IN languages
      ORDER BY tdid tdspras.
    IF keys IS INITIAL.
      result-status = 'NO_TEXT'.
      result-message = '该文本键下没有符合条件的已保存文本。'.
      RETURN.
    ENDIF.

    DATA text_lines TYPE STANDARD TABLE OF tline WITH EMPTY KEY.
    DATA total_lines TYPE i.
    DATA total_chars TYPE i.
    DATA read_count TYPE i.
    DATA failed TYPE abap_bool.
    LOOP AT keys INTO DATA(entry) TO gc_text_limit.
      IF total_lines >= gc_line_limit OR total_chars >= gc_char_limit.
        result-truncated = abap_true.
        EXIT.
      ENDIF.
      CLEAR text_lines.
      CALL FUNCTION 'READ_TEXT'
        EXPORTING client = sy-mandt object = key-object name = key-name id = entry-tdid language = entry-tdspras
        TABLES lines = text_lines
        EXCEPTIONS OTHERS = 1.
      DATA(text) = VALUE ty_text( text_id = entry-tdid language = entry-tdspras status = 'OK' ).
      IF sy-subrc <> 0.
        text-status = 'UNAVAILABLE'.
        failed = abap_true.
      ELSE.
        ADD 1 TO read_count.
        LOOP AT text_lines INTO DATA(line).
          DATA(value) = CONV string( line-tdline ).
          IF total_lines >= gc_line_limit OR total_chars + strlen( value ) > gc_char_limit.
            text-truncated = abap_true.
            result-truncated = abap_true.
            EXIT.
          ENDIF.
          APPEND VALUE #( format_code = line-tdformat text = value ) TO text-lines.
          ADD 1 TO total_lines.
          total_chars = total_chars + strlen( value ).
        ENDLOOP.
      ENDIF.
      SELECT SINGLE tdtext FROM ttxit INTO text-title
        WHERE tdspras = sy-langu AND tdobject = key-object AND tdid = entry-tdid.
      IF text-title IS INITIAL AND sy-langu <> entry-tdspras.
        SELECT SINGLE tdtext FROM ttxit INTO text-title
          WHERE tdspras = entry-tdspras AND tdobject = key-object AND tdid = entry-tdid.
      ENDIF.
      APPEND text TO result-texts.
    ENDLOOP.
    IF lines( keys ) > gc_text_limit. result-truncated = abap_true. ENDIF.
    IF read_count = 0.
      result-status = 'UNAVAILABLE'.
      result-message = '找到了文本键，但 SAP 未能返回正文。'.
    ELSEIF failed = abap_true.
      result-status = 'PARTIAL'.
      result-message = '部分文本未能读取。'.
    ELSE.
      result-status = 'OK'.
    ENDIF.
  ENDMETHOD.

ENDCLASS.
