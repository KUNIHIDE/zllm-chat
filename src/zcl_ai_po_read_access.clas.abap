CLASS zcl_ai_po_read_access DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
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

    CLASS-METHODS authorize IMPORTING document_number TYPE string item_number TYPE string OPTIONAL
      EXPORTING status TYPE string message TYPE string item TYPE ty_purchase_item.
    CLASS-METHODS authorize_item IMPORTING document_number TYPE string item_number TYPE string
      EXPORTING status TYPE string message TYPE string item TYPE ty_purchase_item.
    CLASS-METHODS authority_available IMPORTING auth_object TYPE xuobject transaction TYPE tstc-tcode
      RETURNING VALUE(result) TYPE abap_bool.

  PRIVATE SECTION.
    CONSTANTS gc_not_found TYPE string VALUE '在当前账号可显示的采购订单中未找到此业务键。'.
ENDCLASS.

CLASS zcl_ai_po_read_access IMPLEMENTATION.
  METHOD authorize.
    CLEAR: item, message.
    status = 'INVALID_INPUT'.
    DATA(order_input) = to_upper( document_number ).
    FIND REGEX '^[A-Z0-9]{1,10}$' IN order_input.
    IF sy-subrc <> 0.
      message = '请提供 1 到 10 位字母或数字的准确采购订单号。'.
      RETURN.
    ENDIF.
    DATA normalized_item TYPE ekpo-ebelp.
    IF item_number IS NOT INITIAL.
      FIND REGEX '^[0-9]{1,5}$' IN item_number.
      IF sy-subrc <> 0.
        message = '采购订单行项目号须为 1 到 5 位数字。'.
        RETURN.
      ENDIF.
      normalized_item = item_number.
      IF normalized_item IS INITIAL.
        message = '采购订单行项目号必须大于零。'.
        RETURN.
      ENDIF.
    ENDIF.
    DATA order_number TYPE ekko-ebeln.
    CALL FUNCTION 'CONVERSION_EXIT_ALPHA_INPUT'
      EXPORTING input = order_input IMPORTING output = order_number EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0 OR order_number IS INITIAL.
      message = '无法转换采购订单号，请提供准确的订单号。'.
      RETURN.
    ENDIF.

    status = 'NO_AUTHORITY'.
    message = '当前账号没有 ME23N 显示权限，或系统显示授权检查无法核实。'.
    CHECK authority_available( auth_object = 'S_TCODE' transaction = 'ME23N' ) = abap_true
      AND authority_available( auth_object = 'M_BEST_BSA' transaction = 'ME23N' ) = abap_true
      AND authority_available( auth_object = 'M_BEST_EKO' transaction = 'ME23N' ) = abap_true
      AND authority_available( auth_object = 'M_BEST_EKG' transaction = 'ME23N' ) = abap_true
      AND authority_available( auth_object = 'M_BEST_WRK' transaction = 'ME23N' ) = abap_true.
    AUTHORITY-CHECK OBJECT 'S_TCODE' ID 'TCD' FIELD 'ME23N'.
    CHECK sy-subrc = 0.
    CALL FUNCTION 'AUTHORITY_CHECK_TCODE' EXPORTING tcode = 'ME23N' EXCEPTIONS ok = 0 not_ok = 1 OTHERS = 2.
    CHECK sy-subrc = 0.

    status = 'NOT_FOUND'.
    message = gc_not_found.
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
    IF normalized_item IS INITIAL.
      SELECT DISTINCT werks FROM ekpo INTO TABLE plants WHERE ebeln = order_number AND werks <> space.
    ELSE.
      SELECT SINGLE werks webre loekz pstyp retpo meins FROM ekpo INTO CORRESPONDING FIELDS OF selected
        WHERE ebeln = order_number AND ebelp = normalized_item.
      CHECK sy-subrc = 0.
      plant = selected-werks.
      IF plant IS NOT INITIAL. INSERT plant INTO TABLE plants. ENDIF.
    ENDIF.
    LOOP AT plants INTO plant.
      AUTHORITY-CHECK OBJECT 'M_BEST_WRK' ID 'WERKS' FIELD plant ID 'ACTVT' FIELD '03'.
      IF sy-subrc <> 0. RETURN. ENDIF.
    ENDLOOP.

    selected-document_number = order_number.
    selected-item_number = normalized_item.
    item = selected.
    status = 'OK'.
    CLEAR message.
  ENDMETHOD.

  METHOD authorize_item.
    CLEAR item.
    status = 'INVALID_INPUT'.
    message = '请提供准确的采购订单及行项目号。'.
    CHECK item_number IS NOT INITIAL.

    authorize( EXPORTING document_number = document_number item_number = item_number
      IMPORTING status = status message = message item = item ).
    IF status = 'OK' AND item-werks IS INITIAL.
      " 采购核查看不到行工厂时不能确定权限范围，采购长文本仍沿用其原有显示判断。
      status = 'NOT_FOUND'.
      message = gc_not_found.
      CLEAR item.
    ENDIF.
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
ENDCLASS.
