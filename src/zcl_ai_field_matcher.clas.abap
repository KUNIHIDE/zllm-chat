CLASS zcl_ai_field_matcher DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    TYPES ty_definitions TYPE STANDARD TABLE OF dfies WITH EMPTY KEY.
    TYPES: BEGIN OF ty_hit,
             field_name TYPE fieldname,
             field_path TYPE string,
             label TYPE string,
           END OF ty_hit,
           ty_hits TYPE STANDARD TABLE OF ty_hit WITH EMPTY KEY,
           BEGIN OF ty_result,
             status TYPE string,
             candidates TYPE ty_hits,
           END OF ty_result.

    " eligible 由调用方按当前对象及其访问范围提供。
    CLASS-METHODS match_ddic IMPORTING object_name TYPE ddobjname label TYPE string eligible TYPE ty_definitions
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS match_candidates IMPORTING label TYPE string candidates TYPE ty_hits
      RETURNING VALUE(result) TYPE ty_result.

  PRIVATE SECTION.
    CLASS-METHODS match_technical IMPORTING label TYPE string candidates TYPE ty_hits
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS status_for IMPORTING candidates TYPE ty_hits single_status TYPE string
      RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS technical_name IMPORTING text TYPE clike RETURNING VALUE(result) TYPE string.
    CLASS-METHODS normalized_label IMPORTING text TYPE clike RETURNING VALUE(result) TYPE string.
    CLASS-METHODS matching_ddic_label IMPORTING query TYPE string definition TYPE dfies
      RETURNING VALUE(result) TYPE string.
ENDCLASS.

CLASS zcl_ai_field_matcher IMPLEMENTATION.
  METHOD match_ddic.
    result-status = 'NO_MATCH'.
    IF object_name IS INITIAL OR eligible IS INITIAL. RETURN. ENDIF.

    DATA technical_candidates TYPE ty_hits.
    DATA eligible_names TYPE HASHED TABLE OF fieldname WITH UNIQUE KEY table_line.
    LOOP AT eligible INTO DATA(definition) WHERE fieldname IS NOT INITIAL.
      DATA(name) = CONV fieldname( to_upper( definition-fieldname ) ).
      INSERT name INTO TABLE eligible_names.
      APPEND VALUE #( field_name = name field_path = CONV string( name )
        label = COND #( WHEN definition-scrtext_l IS NOT INITIAL THEN definition-scrtext_l ELSE definition-fieldtext ) )
        TO technical_candidates.
    ENDLOOP.
    result = match_technical( label = label candidates = technical_candidates ).
    IF result-status <> 'NO_MATCH' OR eligible_names IS INITIAL. RETURN. ENDIF.

    DATA(query) = normalized_label( label ).
    IF query IS INITIAL. RETURN. ENDIF.
    DATA locale_candidates TYPE ty_hits.
    DATA languages TYPE STANDARD TABLE OF sylangu WITH EMPTY KEY.
    APPEND sy-langu TO languages.
    IF sy-langu <> '1'. APPEND '1' TO languages. ENDIF.
    IF sy-langu <> 'E'. APPEND 'E' TO languages. ENDIF.
    LOOP AT languages INTO DATA(language).
      DATA definitions TYPE ty_definitions.
      CLEAR definitions.
      CALL FUNCTION 'DDIF_FIELDINFO_GET'
        EXPORTING tabname = object_name langu = language do_not_write = abap_true
        TABLES dfies_tab = definitions
        EXCEPTIONS OTHERS = 1.
      IF sy-subrc <> 0. CONTINUE. ENDIF.
      LOOP AT definitions INTO definition.
        CHECK line_exists( eligible_names[ table_line = definition-fieldname ] ).
        DATA(found_label) = matching_ddic_label( query = query definition = definition ).
        IF found_label IS NOT INITIAL.
          APPEND VALUE #( field_name = definition-fieldname field_path = CONV string( definition-fieldname )
            label = found_label ) TO locale_candidates.
        ENDIF.
      ENDLOOP.
    ENDLOOP.
    result = status_for( candidates = locale_candidates single_status = 'UNIQUE' ).
  ENDMETHOD.

  METHOD match_candidates.
    result = match_technical( label = label candidates = candidates ).
    IF result-status <> 'NO_MATCH'. RETURN. ENDIF.
    DATA(query) = normalized_label( label ).
    IF query IS INITIAL. RETURN. ENDIF.
    DATA matched TYPE ty_hits.
    LOOP AT candidates INTO DATA(candidate) WHERE field_name IS NOT INITIAL.
      IF normalized_label( candidate-label ) = query.
        APPEND candidate TO matched.
      ENDIF.
    ENDLOOP.
    result = status_for( candidates = matched single_status = 'UNIQUE' ).
  ENDMETHOD.

  METHOD match_technical.
    DATA(query) = technical_name( label ).
    DATA matched TYPE ty_hits.
    IF query IS NOT INITIAL.
      LOOP AT candidates INTO DATA(candidate) WHERE field_name IS NOT INITIAL.
        IF technical_name( candidate-field_name ) = query OR technical_name( candidate-field_path ) = query.
          APPEND candidate TO matched.
        ENDIF.
      ENDLOOP.
    ENDIF.
    result = status_for( candidates = matched single_status = 'EXACT' ).
  ENDMETHOD.

  METHOD status_for.
    result-candidates = candidates.
    LOOP AT result-candidates ASSIGNING FIELD-SYMBOL(<candidate>).
      <candidate>-field_name = technical_name( <candidate>-field_name ).
      <candidate>-field_path = technical_name( <candidate>-field_path ).
      IF <candidate>-field_path IS INITIAL. <candidate>-field_path = <candidate>-field_name. ENDIF.
    ENDLOOP.
    SORT result-candidates STABLE BY field_name field_path.
    DELETE ADJACENT DUPLICATES FROM result-candidates COMPARING field_name field_path.
    CASE lines( result-candidates ).
      WHEN 0. result-status = 'NO_MATCH'.
      WHEN 1. result-status = single_status.
      WHEN OTHERS. result-status = 'AMBIGUOUS'.
    ENDCASE.
  ENDMETHOD.

  METHOD technical_name.
    result = to_upper( text ).
    REPLACE ALL OCCURRENCES OF REGEX '^[[:space:]　]+|[[:space:]　]+$' IN result WITH ''.
  ENDMETHOD.

  METHOD normalized_label.
    " 忽略排版标点、空白及大小写，只比较完整标签。
    result = to_upper( text ).
    REPLACE ALL OCCURRENCES OF REGEX '[[:space:][:punct:]　，。、：；？！“”‘’（）【】《》〈〉·—－]+' IN result WITH ''.
  ENDMETHOD.

  METHOD matching_ddic_label.
    DATA(labels) = VALUE string_table( ( CONV string( definition-fieldtext ) ) ( CONV string( definition-reptext ) )
      ( CONV string( definition-scrtext_s ) ) ( CONV string( definition-scrtext_m ) )
      ( CONV string( definition-scrtext_l ) ) ).
    LOOP AT labels INTO DATA(label).
      IF normalized_label( label ) = query.
        result = label.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
