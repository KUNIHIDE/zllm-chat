CLASS zcl_ai_repo_text_reader DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_text_element,
             id TYPE textpool-id,
             key TYPE textpool-key,
             text TYPE string,
             selection_flags TYPE string,
             text_source TYPE string,
             declaration_program TYPE progname,
             declaration_line TYPE i,
             ddic_reference TYPE string,
           END OF ty_text_element,
           BEGIN OF ty_long_text_line,
             format_code TYPE tline-tdformat,
             template_text TYPE string,
             text TYPE string,
           END OF ty_long_text_line,
           BEGIN OF ty_text_result,
             status TYPE string,
             message TYPE string,
             object_name TYPE string,
             package_name TYPE string,
             owner_program TYPE string,
             owner_package_name TYPE string,
             requested_language TYPE string,
             language TYPE sylangu,
             language_iso TYPE t002-laiso,
             short_text_template TYPE string,
             short_text TYPE string,
             supplied_values TYPE string_table,
             long_text_status TYPE string,
             text_elements TYPE STANDARD TABLE OF ty_text_element WITH EMPTY KEY,
             long_text_lines TYPE STANDARD TABLE OF ty_long_text_line WITH EMPTY KEY,
             limited TYPE abap_bool,
             evidence_basis TYPE string,
           END OF ty_text_result.

    CLASS-METHODS read_program_text
      IMPORTING program_name TYPE string object_type TYPE string package_name TYPE string OPTIONAL
                owner_program TYPE string OPTIONAL language TYPE string OPTIONAL
                text_id TYPE string OPTIONAL text_key TYPE string OPTIONAL max_results TYPE i DEFAULT 0
      RETURNING VALUE(result) TYPE ty_text_result.

    CLASS-METHODS read_message_long_text
      IMPORTING message_class TYPE string message_number TYPE string package_name TYPE string OPTIONAL
                language TYPE string OPTIONAL message_v1 TYPE string OPTIONAL message_v2 TYPE string OPTIONAL
                message_v3 TYPE string OPTIONAL message_v4 TYPE string OPTIONAL
                include_long_text TYPE abap_bool DEFAULT abap_true
      RETURNING VALUE(result) TYPE ty_text_result.

  PRIVATE SECTION.
    CONSTANTS gc_name_chars TYPE string VALUE 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/=$'.
    CONSTANTS gc_max_text_lines TYPE i VALUE 200.
    CONSTANTS gc_max_text_chars TYPE i VALUE 20000.

    TYPES: BEGIN OF ty_selection_declaration,
             field_name TYPE textpool-key,
             operator TYPE string,
             reference TYPE string,
             program TYPE progname,
             line TYPE i,
           END OF ty_selection_declaration,
           ty_selection_declarations TYPE STANDARD TABLE OF ty_selection_declaration WITH EMPTY KEY,
           ty_declared_tables TYPE SORTED TABLE OF tabname WITH UNIQUE KEY table_line.

    CLASS-METHODS resolve_language IMPORTING requested TYPE string RETURNING VALUE(result) TYPE sylangu.
    CLASS-METHODS normalize_language IMPORTING requested TYPE string RETURNING VALUE(result) TYPE string.
    CLASS-METHODS resolve_text_owner
      IMPORTING repo TYPE REF TO zcl_ai_repository include_name TYPE progname
                owner_name TYPE progname package_filter TYPE string
      CHANGING result TYPE ty_text_result.
    CLASS-METHODS scan_selection_declarations IMPORTING program TYPE progname
      CHANGING declarations TYPE ty_selection_declarations declared_tables TYPE ty_declared_tables.
    CLASS-METHODS resolve_selection_text IMPORTING declarations TYPE ty_selection_declarations
                declared_tables TYPE ty_declared_tables language TYPE sylangu
      CHANGING element TYPE ty_text_element.
    CLASS-METHODS display_ddic_allowed IMPORTING name TYPE tadir-obj_name kind TYPE tadir-object
      RETURNING VALUE(allowed) TYPE abap_bool.
    CLASS-METHODS render_message
      IMPORTING template TYPE string variables TYPE string_table long_text TYPE abap_bool
      RETURNING VALUE(result) TYPE string.
ENDCLASS.

CLASS zcl_ai_repo_text_reader IMPLEMENTATION.
  METHOD normalize_language.
    result = condense( requested ).
    " 单字符 SAP 语言键区分大小写，ISO 双字符代码统一大写。
    IF strlen( result ) = 2. result = to_upper( result ). ENDIF.
  ENDMETHOD.

  METHOD resolve_language.
    CASE strlen( requested ).
      WHEN 0. result = sy-langu.
      WHEN 1. SELECT SINGLE spras INTO result FROM t002 WHERE spras = requested.
      WHEN 2. SELECT SINGLE spras INTO result FROM t002 WHERE laiso = requested.
    ENDCASE.
  ENDMETHOD.

  METHOD read_program_text.
    DATA(name) = to_upper( condense( program_name ) ).
    DATA(kind) = to_upper( condense( object_type ) ).
    DATA(package_filter) = to_upper( condense( package_name ) ).
    DATA(owner) = to_upper( condense( owner_program ) ).
    DATA(element_id) = to_upper( condense( text_id ) ).
    DATA(element_key) = to_upper( condense( text_key ) ).
    result = VALUE #( object_name = name requested_language = normalize_language( language ) status = 'INVALID_INPUT' ).

    CASE element_id.
      WHEN 'SYMBOL'. element_id = 'I'.
      WHEN 'SELECTION'. element_id = 'S'.
      WHEN 'TITLE'. element_id = 'R'.
      WHEN 'HEADING' OR 'LIST_HEADING'. element_id = 'T'.
      WHEN 'COLUMN_HEADING'. element_id = 'H'.
    ENDCASE.
    IF element_key CP 'TEXT-+++' AND ( element_id IS INITIAL OR element_id = 'I' ).
      element_id = 'I'.
      element_key = element_key+5(3).
    ENDIF.
    IF name IS INITIAL OR strlen( name ) > 40 OR name CN gc_name_chars
       OR ( kind <> 'PROG' AND kind <> 'INCL' )
       OR strlen( owner ) > 40 OR owner CN gc_name_chars
       OR ( kind = 'PROG' AND owner IS NOT INITIAL AND owner <> name )
       OR strlen( package_filter ) > 30 OR package_filter CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
       OR max_results < 0 OR max_results > gc_max_text_lines
       OR strlen( element_id ) > 1 OR element_id CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
       OR strlen( element_key ) > 8 OR element_key CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_'.
      result-message = 'Provide an exact ABAP program or Include, optional host program, text category and key.'.
      RETURN.
    ENDIF.

    DATA(lang) = resolve_language( result-requested_language ).
    IF lang IS INITIAL.
      result-message = 'Use a valid SAP language key or two-letter ISO language code.'.
      RETURN.
    ENDIF.
    DATA(repo) = NEW zcl_ai_repository( ).
    DATA(identity) = repo->get_object_info( VALUE #( object_name = name object_type = kind package_name = package_filter ) ).
    IF identity-status <> 'OK' OR lines( identity-objects ) <> 1
       OR identity-objects[ 1 ]-source_status <> 'READABLE'.
      result-status = 'NOT_FOUND'.
      result-message = 'No visible active program or Include in the requested package scope.'.
      RETURN.
    ENDIF.
    result-package_name = identity-objects[ 1 ]-package_name.
    IF kind = 'PROG'.
      result-owner_program = name.
      result-owner_package_name = result-package_name.
    ELSE.
      resolve_text_owner( EXPORTING repo = repo include_name = CONV #( name ) owner_name = CONV #( owner )
                                    package_filter = package_filter CHANGING result = result ).
      CHECK result-owner_program IS NOT INITIAL.
    ENDIF.

    DATA active_pool TYPE STANDARD TABLE OF textpool WITH EMPTY KEY.
    DATA main_program TYPE progname.
    main_program = result-owner_program.
    READ TEXTPOOL main_program INTO active_pool LANGUAGE lang STATE 'A'.
    result-evidence_basis = 'SAP_ACTIVE_TEXTPOOL'.
    IF sy-subrc <> 0.
      result-status = 'NO_TEXT_IN_LANGUAGE'.
      result-message = 'The active program text pool has no entries in the requested language.'.
      RETURN.
    ENDIF.
    result-language = lang.
    SELECT SINGLE laiso FROM t002 INTO result-language_iso WHERE spras = lang.
    SORT active_pool BY id key.
    DATA(limit) = COND i( WHEN max_results = 0 THEN 40 ELSE max_results ).
    DATA(total_chars) = 0.
    DATA declarations TYPE ty_selection_declarations.
    DATA declared_tables TYPE ty_declared_tables.
    DATA scanned_declarations TYPE abap_bool.
    LOOP AT active_pool INTO DATA(row).
      CHECK ( element_id IS INITIAL OR element_id = row-id ) AND ( element_key IS INITIAL OR element_key = row-key ).
      IF lines( result-text_elements ) >= limit.
        result-limited = abap_true.
        EXIT.
      ENDIF.
      DATA(element) = VALUE ty_text_element( id = row-id key = row-key text = row-entry text_source = 'TEXTPOOL' ).
      IF row-id = 'S'.
        " 选择文本的前八位是 SAP 控制信息，后面才是维护文本。
        element-selection_flags = row-entry(8).
        element-text = row-entry+8.
        IF row-entry(1) = 'D'.
          IF scanned_declarations = abap_false.
            scan_selection_declarations( EXPORTING program = main_program
              CHANGING declarations = declarations declared_tables = declared_tables ).
            IF kind = 'INCL'.
              scan_selection_declarations( EXPORTING program = CONV #( name )
                CHANGING declarations = declarations declared_tables = declared_tables ).
            ENDIF.
            scanned_declarations = abap_true.
          ENDIF.
          resolve_selection_text( EXPORTING declarations = declarations declared_tables = declared_tables language = lang
            CHANGING element = element ).
        ENDIF.
      ENDIF.
      IF total_chars + strlen( element-text ) > gc_max_text_chars.
        result-limited = abap_true.
        EXIT.
      ENDIF.
      total_chars = total_chars + strlen( element-text ).
      APPEND element TO result-text_elements.
    ENDLOOP.
    IF result-text_elements IS INITIAL.
      result-status = 'NOT_FOUND'.
      result-message = 'The active text pool contains no text matching the supplied category and key.'.
    ELSE.
      result-status = 'OK'.
    ENDIF.
  ENDMETHOD.

  METHOD scan_selection_declarations.
    DATA source TYPE STANDARD TABLE OF string WITH EMPTY KEY.
    DATA tokens TYPE STANDARD TABLE OF stokes WITH EMPTY KEY.
    DATA statements TYPE STANDARD TABLE OF sstmnt WITH EMPTY KEY.
    READ REPORT program INTO source STATE 'A'.
    CHECK sy-subrc = 0 AND lines( source ) <= 10000.
    SCAN ABAP-SOURCE source TOKENS INTO tokens STATEMENTS INTO statements WITHOUT TRMAC.
    CHECK sy-subrc <= 1.
    LOOP AT statements INTO DATA(statement).
      CHECK statement-to > statement-from.
      DATA(keyword) = tokens[ statement-from ]-str.
      CHECK keyword = 'PARAMETERS' OR keyword = 'SELECT-OPTIONS' OR keyword = 'TABLES'.
      DATA(name_index) = statement-from + 1.
      DATA(name) = tokens[ name_index ]-str.
      IF keyword = 'TABLES'.
        IF strlen( name ) <= 30 AND name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/'.
          INSERT CONV tabname( name ) INTO TABLE declared_tables.
        ENDIF.
        CONTINUE.
      ENDIF.
      DATA(reference_index) = name_index + 2.
      CHECK reference_index <= statement-to AND strlen( name ) <= 8.
      DATA(operator) = tokens[ name_index + 1 ]-str.
      APPEND VALUE #( field_name = name operator = operator reference = tokens[ reference_index ]-str
        program = program line = tokens[ name_index ]-row ) TO declarations.
    ENDLOOP.
  ENDMETHOD.

  METHOD resolve_selection_text.
    element-text_source = 'DDIC_REFERENCE_UNRESOLVED'.
    CLEAR element-text.
    DATA matches TYPE ty_selection_declarations.
    LOOP AT declarations INTO DATA(declaration) WHERE field_name = element-key.
      APPEND declaration TO matches.
    ENDLOOP.
    CHECK lines( matches ) = 1.
    declaration = matches[ 1 ].
    element-declaration_program = declaration-program.
    element-declaration_line = declaration-line.
    CHECK declaration-operator = 'TYPE' OR declaration-operator = 'LIKE' OR declaration-operator = 'FOR'.

    DATA data_element TYPE rollname.
    IF declaration-reference CS '-'.
      SPLIT declaration-reference AT '-' INTO TABLE DATA(parts).
      CHECK lines( parts ) = 2.
      DATA(table_name) = parts[ 1 ].
      DATA(field_name) = parts[ 2 ].
      CHECK table_name IS NOT INITIAL AND strlen( table_name ) <= 30 AND table_name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/'
        AND field_name IS NOT INITIAL AND strlen( field_name ) <= 30 AND field_name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_'.
      IF declaration-operator <> 'TYPE' AND NOT line_exists( declared_tables[ table_line = CONV tabname( table_name ) ] ).
        RETURN.
      ENDIF.
      CHECK display_ddic_allowed( name = CONV #( table_name ) kind = 'TABL' ) = abap_true.
      SELECT SINGLE rollname INTO data_element FROM dd03l
        WHERE tabname = table_name AND fieldname = field_name AND as4local = 'A' AND as4vers = '0000'.
    ELSEIF declaration-operator = 'TYPE' AND strlen( declaration-reference ) <= 30
      AND declaration-reference CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/'.
      data_element = declaration-reference.
    ENDIF.
    CHECK data_element IS NOT INITIAL AND display_ddic_allowed( name = CONV #( data_element ) kind = 'DTEL' ) = abap_true.
    element-ddic_reference = declaration-reference.

    DATA labels TYPE dd04t.
    SELECT SINGLE scrtext_s scrtext_m scrtext_l reptext FROM dd04t INTO CORRESPONDING FIELDS OF labels
      WHERE rollname = data_element AND ddlanguage = language AND as4local = 'A' AND as4vers = '0000'.
    CHECK sy-subrc = 0.
    element-text = COND #( WHEN labels-scrtext_m IS NOT INITIAL THEN labels-scrtext_m
                          WHEN labels-scrtext_l IS NOT INITIAL THEN labels-scrtext_l
                          WHEN labels-scrtext_s IS NOT INITIAL THEN labels-scrtext_s
                          ELSE labels-reptext ).
    IF element-text IS NOT INITIAL. element-text_source = 'DDIC_FIELD_LABEL'. ENDIF.
  ENDMETHOD.

  METHOD display_ddic_allowed.
    DATA package TYPE devclass.
    SELECT SINGLE devclass INTO package FROM tadir
      WHERE pgmid = 'R3TR' AND object = kind AND obj_name = name AND delflag = space.
    CHECK sy-subrc = 0 AND package IS NOT INITIAL.
    AUTHORITY-CHECK OBJECT 'S_DEVELOP' ID 'ACTVT' FIELD '03' ID 'DEVCLASS' FIELD package
      ID 'OBJTYPE' FIELD kind ID 'OBJNAME' FIELD name ID 'P_GROUP' DUMMY.
    allowed = boolc( sy-subrc = 0 ).
  ENDMETHOD.

  METHOD resolve_text_owner.
    DATA host TYPE progname.
    host = owner_name.
    IF host IS INITIAL.
      DATA owners TYPE STANDARD TABLE OF progname WITH EMPTY KEY.
      " 先按包和实际读取权限筛选，再判断是否有多个可选宿主。
      SELECT DISTINCT master FROM d010inc INTO TABLE owners UP TO 101 ROWS
        WHERE include = include_name AND master <> include_name ORDER BY master.
      LOOP AT owners INTO DATA(candidate) TO 100.
        DATA(visible) = repo->get_object_info( VALUE #( object_name = candidate object_type = 'PROG' package_name = package_filter ) ).
        CHECK visible-status = 'OK' AND lines( visible-objects ) = 1 AND visible-objects[ 1 ]-source_status = 'READABLE'.
        IF host IS NOT INITIAL.
          result-status = 'OWNER_REQUIRED'.
          result-message = 'Multiple visible programs host this Include. Supply an exact host program.'.
          RETURN.
        ENDIF.
        host = candidate.
      ENDLOOP.
      IF lines( owners ) > 100.
        result-status = 'OWNER_REQUIRED'.
        result-message = 'The bounded directory scan could not verify a unique visible host. Supply an exact host program.'.
        RETURN.
      ELSEIF host IS INITIAL.
        result-status = 'NOT_FOUND'.
        result-message = 'No readable active host for this Include in the requested package scope.'.
        RETURN.
      ENDIF.
    ELSE.
      DATA matched_host TYPE d010inc-master.
      SELECT SINGLE master INTO matched_host FROM d010inc WHERE master = host AND include = include_name.
      IF sy-subrc <> 0 OR host = include_name.
        result-status = 'NOT_FOUND'.
        result-message = 'No readable active host for this Include in the requested package scope.'.
        RETURN.
      ENDIF.
    ENDIF.
    DATA(owner_identity) = repo->get_object_info( VALUE #( object_name = host object_type = 'PROG' package_name = package_filter ) ).
    IF owner_identity-status <> 'OK' OR lines( owner_identity-objects ) <> 1
       OR owner_identity-objects[ 1 ]-source_status <> 'READABLE'.
      result-status = 'NOT_FOUND'.
      result-message = 'No readable active host for this Include in the requested package scope.'.
      RETURN.
    ENDIF.
    result-owner_program = host.
    result-owner_package_name = owner_identity-objects[ 1 ]-package_name.
  ENDMETHOD.

  METHOD read_message_long_text.
    DATA(name) = to_upper( condense( message_class ) ).
    DATA(package_filter) = to_upper( condense( package_name ) ).
    result = VALUE #( object_name = name requested_language = normalize_language( language ) status = 'INVALID_INPUT' ).
    IF name IS INITIAL OR strlen( name ) > 20 OR name CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
       OR strlen( package_filter ) > 30 OR package_filter CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
       OR strlen( message_number ) <> 3 OR message_number CN '0123456789'
       OR strlen( message_v1 ) > 50 OR strlen( message_v2 ) > 50 OR strlen( message_v3 ) > 50 OR strlen( message_v4 ) > 50.
      result-message = 'Provide an exact message class, three-digit number and up to four values of at most 50 characters.'.
      RETURN.
    ENDIF.
    DATA(lang) = resolve_language( result-requested_language ).
    IF lang IS INITIAL.
      result-message = 'Use a valid SAP language key or two-letter ISO language code.'.
      RETURN.
    ENDIF.

    DATA directory_key TYPE tadir-obj_name.
    DATA actual_package TYPE devclass.
    directory_key = name.
    SELECT SINGLE devclass INTO actual_package FROM tadir
      WHERE pgmid = 'R3TR' AND object = 'MSAG' AND obj_name = directory_key AND delflag = space.
    IF sy-subrc <> 0 OR actual_package IS INITIAL OR ( package_filter IS NOT INITIAL AND package_filter <> actual_package )
       OR zcl_ai_tool_read_table_data=>authority_enabled( auth_object = 'S_DEVELOP' transaction = 'ZAI' ) = abap_false.
      result-status = 'NOT_FOUND'.
      result-message = 'No visible message class in the requested scope.'.
      RETURN.
    ENDIF.
    AUTHORITY-CHECK OBJECT 'S_DEVELOP' ID 'ACTVT' FIELD '03' ID 'DEVCLASS' FIELD actual_package
      ID 'OBJTYPE' FIELD 'MSAG' ID 'OBJNAME' FIELD directory_key ID 'P_GROUP' FIELD space.
    IF sy-subrc <> 0.
      result-status = 'NOT_FOUND'.
      result-message = 'No visible message class in the requested scope.'.
      RETURN.
    ENDIF.
    result-package_name = actual_package.

    DATA msg_class TYPE symsgid.
    DATA msg_no TYPE symsgno.
    DATA short_template TYPE t100-text.
    msg_class = name.
    msg_no = message_number.
    SELECT SINGLE text INTO short_template FROM t100 WHERE sprsl = lang AND arbgb = msg_class AND msgnr = msg_no.
    IF sy-subrc <> 0.
      DATA stored_language TYPE sylangu.
      SELECT SINGLE sprsl INTO stored_language FROM t100 WHERE arbgb = msg_class AND msgnr = msg_no.
      IF sy-subrc = 0.
        result-status = 'NO_TEXT_IN_LANGUAGE'.
        result-message = 'This message has no stored short text in the requested language.'.
      ELSE.
        result-status = 'NOT_FOUND'.
        result-message = 'No message was found with this class and number.'.
      ENDIF.
      RETURN.
    ENDIF.
    result-language = lang.
    SELECT SINGLE laiso FROM t002 INTO result-language_iso WHERE spras = lang.
    result-short_text_template = short_template.
    IF message_v1 IS NOT INITIAL OR message_v2 IS NOT INITIAL OR message_v3 IS NOT INITIAL OR message_v4 IS NOT INITIAL.
      result-supplied_values = VALUE #( ( message_v1 ) ( message_v2 ) ( message_v3 ) ( message_v4 ) ).
    ENDIF.
    result-short_text = render_message( template = result-short_text_template variables = result-supplied_values long_text = abap_false ).
    result-status = 'OK'.
    result-evidence_basis = 'SAP_T100_EXACT_LANGUAGE'.
    result-long_text_status = 'NOT_REQUESTED'.
    CHECK include_long_text = abap_true.

    DATA doc_key TYPE dokil-object.
    DATA doc_head TYPE thead.
    DATA doc_state TYPE dokhl-dokstate.
    DATA doc_lines TYPE STANDARD TABLE OF tline WITH EMPTY KEY.
    " NA 的对象键为消息类紧接三位编号。短消息类不补空格。
    CONCATENATE msg_class msg_no INTO doc_key.
    CALL FUNCTION 'DOCU_GET'
      EXPORTING id = 'NA' langu = lang object = doc_key version_active_or_last = 'A'
      IMPORTING dokstate = doc_state head = doc_head
      TABLES line = doc_lines
      EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0 OR doc_lines IS INITIAL OR doc_head-tdspras <> lang OR doc_state <> 'A'.
      result-status = 'NO_LONG_TEXT'.
      result-long_text_status = 'NOT_FOUND'.
      result-message = 'The short text was verified. No active SE91 long text in the same language was verified.'.
      RETURN.
    ENDIF.
    result-long_text_status = 'OK'.
    result-evidence_basis = 'SAP_T100_AND_ACTIVE_NA_DOCUMENTATION'.
    DATA(total_chars) = 0.
    LOOP AT doc_lines INTO DATA(doc_line).
      DATA(line) = VALUE ty_long_text_line( format_code = doc_line-tdformat template_text = doc_line-tdline ).
      line-text = render_message( template = line-template_text variables = result-supplied_values long_text = abap_true ).
      IF lines( result-long_text_lines ) >= gc_max_text_lines OR total_chars + strlen( line-text ) > gc_max_text_chars.
        result-limited = abap_true.
        EXIT.
      ENDIF.
      total_chars = total_chars + strlen( line-text ).
      APPEND line TO result-long_text_lines.
    ENDLOOP.
  ENDMETHOD.

  METHOD render_message.
    result = template.
    CHECK variables IS NOT INITIAL.
    DATA matches TYPE match_result_tab.
    IF long_text = abap_true.
      FIND ALL OCCURRENCES OF REGEX '&V[1-4]&' IN template RESULTS matches.
    ELSE.
      FIND ALL OCCURRENCES OF REGEX '&&|&[1-4]|&' IN template RESULTS matches.
    ENDIF.
    CHECK matches IS NOT INITIAL.

    CLEAR result.
    DATA cursor TYPE i.
    DATA position TYPE i.
    DATA sequential TYPE i.
    LOOP AT matches INTO DATA(token).
      DATA(prefix_length) = token-offset - cursor.
      IF prefix_length > 0.
        result = result && template+cursor(prefix_length).
      ENDIF.
      DATA(placeholder) = template+token-offset(token-length).
      IF placeholder = '&&'.
        result = result && placeholder(1).
      ELSE.
        IF long_text = abap_true.
          position = placeholder+2(1).
        ELSEIF token-length = 2.
          position = placeholder+1(1).
        ELSE.
          ADD 1 TO sequential.
          position = sequential.
        ENDIF.
        READ TABLE variables INDEX position INTO DATA(variable).
        IF sy-subrc = 0 AND variable IS NOT INITIAL.
          result = result && variable.
        ELSE.
          result = result && placeholder.
        ENDIF.
      ENDIF.
      cursor = token-offset + token-length.
    ENDLOOP.
    IF cursor < strlen( template ).
      result = result && template+cursor.
    ENDIF.
  ENDMETHOD.
ENDCLASS.
