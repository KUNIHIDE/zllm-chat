CLASS zcl_ai_chat_files DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CONSTANTS max_files_per_turn TYPE i VALUE 4.
    CONSTANTS max_files_per_session TYPE i VALUE 16.
    CONSTANTS max_file_bytes TYPE i VALUE 524288.
    CONSTANTS max_archive_bytes TYPE i VALUE 8388608.
    TYPES: BEGIN OF ty_file,
             id TYPE sysuuid_c32,
             filename TYPE string,
             format TYPE string,
             bytes TYPE i,
             row_count TYPE i,
             limited TYPE abap_bool,
             from_answer TYPE abap_bool,
           END OF ty_file,
           BEGIN OF ty_card,
             question TYPE i,
             file TYPE ty_file,
           END OF ty_card,
           ty_cards TYPE STANDARD TABLE OF ty_card WITH EMPTY KEY,
           BEGIN OF ty_blob,
             file TYPE ty_file,
             body TYPE xstring,
           END OF ty_blob,
           ty_blobs TYPE HASHED TABLE OF ty_blob WITH UNIQUE KEY file-id.

    CLASS-METHODS filename IMPORTING title TYPE string format TYPE string RETURNING VALUE(result) TYPE string.
    CLASS-METHODS make_text IMPORTING text TYPE string RETURNING VALUE(body) TYPE xstring.
    CLASS-METHODS make_table IMPORTING data TYPE zcl_ai_tool_read_table_data=>ty_result format TYPE string
      RETURNING VALUE(body) TYPE xstring.
    CLASS-METHODS stage IMPORTING blob TYPE ty_blob RETURNING VALUE(saved) TYPE abap_bool.
    CLASS-METHODS pending IMPORTING id TYPE sysuuid_c32 RETURNING VALUE(blob) TYPE ty_blob.
    CLASS-METHODS archive IMPORTING conversation TYPE sysuuid_c32 RETURNING VALUE(blobs) TYPE ty_blobs.
    CLASS-METHODS save_archive IMPORTING conversation TYPE sysuuid_c32 blobs TYPE ty_blobs
      RETURNING VALUE(saved) TYPE abap_bool.
    CLASS-METHODS delete_archive IMPORTING conversation TYPE sysuuid_c32 RAISING cx_sy_open_sql_db.
    CLASS-METHODS clear_pending IMPORTING id TYPE sysuuid_c32 RAISING cx_sy_open_sql_db.
    CLASS-METHODS valid_id IMPORTING id TYPE sysuuid_c32 RETURNING VALUE(valid) TYPE abap_bool.

  PRIVATE SECTION.
    TYPES: BEGIN OF ty_key, owner TYPE syuname, conv_id TYPE sysuuid_c32, END OF ty_key.
    CLASS-METHODS cutoff RETURNING VALUE(result) TYPE timestampl RAISING cx_parameter_invalid_range cx_parameter_invalid_type.
    CLASS-METHODS csv IMPORTING data TYPE zcl_ai_tool_read_table_data=>ty_result RETURNING VALUE(body) TYPE xstring.
    CLASS-METHODS csv_cell IMPORTING value TYPE string RETURNING VALUE(cell) TYPE string.
    CLASS-METHODS xlsx IMPORTING data TYPE zcl_ai_tool_read_table_data=>ty_result RETURNING VALUE(body) TYPE xstring.
    CLASS-METHODS xlsx_cell IMPORTING value TYPE string row TYPE i col TYPE i RETURNING VALUE(cell) TYPE string.
ENDCLASS.

CLASS zcl_ai_chat_files IMPLEMENTATION.
  METHOD filename.
    CHECK format = 'MD' OR format = 'TXT' OR format = 'ABAP' OR format = 'CSV' OR format = 'XLSX'.
    DATA(stem) = condense( title ).
    DATA(extension) = to_lower( format ).
    REPLACE ALL OCCURRENCES OF REGEX '[[:cntrl:]<>:"/\\|?*]' IN stem WITH '_'.
    REPLACE ALL OCCURRENCES OF REGEX '^[. ]+|[. ]+$' IN stem WITH ''.
    FIND REGEX '\.[^.]+$' IN stem MATCH OFFSET DATA(suffix).
    IF sy-subrc = 0.
      IF to_lower( substring( val = stem off = suffix + 1 ) ) = extension.
        stem = substring( val = stem len = suffix ).
      ENDIF.
    ENDIF.
    IF strlen( stem ) > 100. stem = stem(100). ENDIF.
    REPLACE ALL OCCURRENCES OF REGEX '[. ]+$' IN stem WITH ''.
    FIND REGEX '^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(\.|$)' IN stem IGNORING CASE.
    IF sy-subrc = 0. stem = 'ZAI_' && stem. ENDIF.
    IF stem IS INITIAL. stem = 'ZAI'. ENDIF.
    result = |{ stem }.{ extension }|.
  ENDMETHOD.

  METHOD make_text.
    CHECK strlen( text ) <= max_file_bytes.
    FIND REGEX '[^[:space:]]' IN text.
    CHECK sy-subrc = 0.
    body = cl_abap_codepage=>convert_to( source = text codepage = 'UTF-8' ).
    IF xstrlen( body ) > max_file_bytes. CLEAR body. ENDIF.
  ENDMETHOD.

  METHOD make_table.
    CHECK data-status = 'OK' AND data-rows IS NOT INITIAL AND lines( data-rows ) <= 100
      AND data-columns IS NOT INITIAL AND lines( data-columns ) <= 192.
    DATA(chars) = 0.
    LOOP AT data-rows INTO DATA(row).
      IF lines( row-cells ) <> lines( data-columns ). RETURN. ENDIF.
      LOOP AT row-cells INTO DATA(cell).
        chars = chars + strlen( cell-value ).
        IF chars > max_file_bytes. RETURN. ENDIF.
      ENDLOOP.
    ENDLOOP.
    CASE format.
      WHEN 'CSV'. body = csv( data ).
      WHEN 'XLSX'. body = xlsx( data ).
    ENDCASE.
    IF xstrlen( body ) > max_file_bytes. CLEAR body. ENDIF.
  ENDMETHOD.

  METHOD csv_cell.
    cell = value.
    " 表格软件可能将外部字符串识别为公式。
    FIND REGEX '^[[:space:][:cntrl:]]*[=+@-]|^[[:cntrl:]]' IN cell.
    IF sy-subrc = 0.
      cell = `'` && cell.
    ENDIF.
    REPLACE ALL OCCURRENCES OF '"' IN cell WITH '""'.
    cell = '"' && cell && '"'.
  ENDMETHOD.

  METHOD csv.
    DATA rows TYPE string_table.
    DATA fields TYPE string_table.
    LOOP AT data-columns INTO DATA(column).
      APPEND csv_cell( column-label ) TO fields.
    ENDLOOP.
    APPEND concat_lines_of( table = fields sep = ',' ) TO rows.
    LOOP AT data-rows INTO DATA(row).
      CLEAR fields.
      LOOP AT row-cells INTO DATA(cell).
        APPEND csv_cell( cell-value ) TO fields.
      ENDLOOP.
      APPEND concat_lines_of( table = fields sep = ',' ) TO rows.
    ENDLOOP.
    DATA(text) = concat_lines_of( table = rows sep = cl_abap_char_utilities=>cr_lf ) && cl_abap_char_utilities=>cr_lf.
    DATA bom TYPE x LENGTH 3 VALUE 'EFBBBF'.
    DATA(utf8) = cl_abap_codepage=>convert_to( source = text codepage = 'UTF-8' ).
    CONCATENATE bom utf8 INTO body IN BYTE MODE.
  ENDMETHOD.

  METHOD xlsx_cell.
    " 以字符串写入业务键，保留前导零并阻止公式执行。
    CONSTANTS alphabet TYPE c LENGTH 26 VALUE 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.
    DATA(index) = col.
    DATA(position) = CONV string( '' ).
    WHILE index > 0.
      SUBTRACT 1 FROM index.
      DATA(letter) = index MOD 26.
      position = alphabet+letter(1) && position.
      index = index DIV 26.
    ENDWHILE.
    DATA(text) = value.
    " 保留输入字面上的 OOXML 转义标记，XML 不支持的控制符转为空格。
    REPLACE ALL OCCURRENCES OF REGEX '(_)([xX][0-9a-fA-F]{4}_)' IN text WITH '_x005F_$2'.
    text = escape( val = text format = cl_abap_format=>e_xml_text ).
    DATA(cr) = cl_abap_char_utilities=>cr_lf+0(1).
    REPLACE ALL OCCURRENCES OF cr IN text WITH '&#13;'.
    REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>newline IN text WITH '&#10;'.
    REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>horizontal_tab IN text WITH '&#9;'.
    REPLACE ALL OCCURRENCES OF REGEX '[[:cntrl:]]' IN text WITH ' '.
    cell = |<c r="{ position }{ row }" t="inlineStr"><is><t xml:space="preserve">|
      && text && '</t></is></c>'.
  ENDMETHOD.

  METHOD xlsx.
    CONSTANTS sheet_ns TYPE string VALUE 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'.
    CONSTANTS rel_ns TYPE string VALUE 'http://schemas.openxmlformats.org/officeDocument/2006/relationships'.
    CONSTANTS pack_ns TYPE string VALUE 'http://schemas.openxmlformats.org/package/2006/relationships'.
    DATA lines TYPE string_table.
    APPEND |<worksheet xmlns="{ sheet_ns }"><sheetData><row r="1">| TO lines.
    LOOP AT data-columns INTO DATA(column).
      APPEND xlsx_cell( value = column-label row = 1 col = sy-tabix ) TO lines.
    ENDLOOP.
    APPEND '</row>' TO lines.
    LOOP AT data-rows INTO DATA(row).
      DATA(row_number) = sy-tabix + 1.
      APPEND |<row r="{ row_number }">| TO lines.
      LOOP AT row-cells INTO DATA(cell).
        IF cell-is_null = abap_false.
          APPEND xlsx_cell( value = cell-value row = row_number col = sy-tabix ) TO lines.
        ENDIF.
      ENDLOOP.
      APPEND '</row>' TO lines.
    ENDLOOP.
    APPEND '</sheetData></worksheet>' TO lines.
    DATA(zip) = NEW cl_abap_zip( ).
    DATA(xml) = '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      && '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      && '<Default Extension="xml" ContentType="application/xml"/>'
      && '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      && '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
      && '</Types>'.
    zip->add( name = '[Content_Types].xml' content = cl_abap_codepage=>convert_to( source = xml codepage = 'UTF-8' ) ).
    xml = |<Relationships xmlns="{ pack_ns }"><Relationship Id="rId1" Type="{ rel_ns }/officeDocument" Target="xl/workbook.xml"/>|
      && '</Relationships>'.
    zip->add( name = '_rels/.rels' content = cl_abap_codepage=>convert_to( source = xml codepage = 'UTF-8' ) ).
    xml = |<workbook xmlns="{ sheet_ns }" xmlns:r="{ rel_ns }"><sheets><sheet name="SAP" sheetId="1" r:id="rId1"/></sheets></workbook>|.
    zip->add( name = 'xl/workbook.xml' content = cl_abap_codepage=>convert_to( source = xml codepage = 'UTF-8' ) ).
    xml = |<Relationships xmlns="{ pack_ns }"><Relationship Id="rId1" Type="{ rel_ns }/worksheet" Target="worksheets/sheet1.xml"/>|
      && '</Relationships>'.
    zip->add( name = 'xl/_rels/workbook.xml.rels' content = cl_abap_codepage=>convert_to( source = xml codepage = 'UTF-8' ) ).
    xml = concat_lines_of( table = lines ).
    zip->add( name = 'xl/worksheets/sheet1.xml' content = cl_abap_codepage=>convert_to( source = xml codepage = 'UTF-8' ) ).
    body = zip->save( ).
  ENDMETHOD.

  METHOD valid_id.
    FIND REGEX '^[0-9A-F]{32}$' IN id.
    valid = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD cutoff.
    DATA now TYPE timestampl.
    GET TIME STAMP FIELD now.
    result = cl_abap_tstmp=>subtractsecs( tstmp = now secs = 86400 ).
  ENDMETHOD.

  METHOD stage.
    CHECK valid_id( blob-file-id ) = abap_true AND blob-body IS NOT INITIAL AND xstrlen( blob-body ) <= max_file_bytes.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = blob-file-id ).
    DATA row TYPE zllm_chat_hist.
    GET TIME STAMP FIELD row-updated_at.
    TRY.
        DATA(expired) = cutoff( ).
        DELETE FROM zllm_chat_hist WHERE relid = 'GF' AND owner = sy-uname AND updated_at < expired.
        EXPORT file = blob TO DATABASE zllm_chat_hist(gf) FROM row ID key COMPRESSION ON.
        saved = boolc( sy-subrc = 0 ).
        IF saved = abap_true. COMMIT WORK AND WAIT. ELSE. ROLLBACK WORK. ENDIF.
      CATCH cx_root.
        ROLLBACK WORK.
        CLEAR saved.
    ENDTRY.
  ENDMETHOD.

  METHOD pending.
    CHECK valid_id( id ) = abap_true.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = id ).
    DATA row TYPE zllm_chat_hist.
    TRY.
        IMPORT file = blob FROM DATABASE zllm_chat_hist(gf) TO row ID key.
        IF sy-subrc <> 0 OR row-updated_at < cutoff( ) OR blob-file-id <> id. CLEAR blob. ENDIF.
      CATCH cx_root.
        CLEAR blob.
    ENDTRY.
  ENDMETHOD.

  METHOD archive.
    CHECK valid_id( conversation ) = abap_true.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = conversation ).
    IMPORT files = blobs FROM DATABASE zllm_chat_hist(cf) ID key.
  ENDMETHOD.

  METHOD save_archive.
    CHECK valid_id( conversation ) = abap_true AND lines( blobs ) <= max_files_per_session.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = conversation ).
    DATA row TYPE zllm_chat_hist.
    GET TIME STAMP FIELD row-updated_at.
    EXPORT files = blobs TO DATABASE zllm_chat_hist(cf) FROM row ID key COMPRESSION ON.
    saved = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD delete_archive.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = conversation ).
    DELETE FROM DATABASE zllm_chat_hist(cf) ID key.
  ENDMETHOD.

  METHOD clear_pending.
    DATA(key) = VALUE ty_key( owner = sy-uname conv_id = id ).
    DELETE FROM DATABASE zllm_chat_hist(gf) ID key.
  ENDMETHOD.
ENDCLASS.
