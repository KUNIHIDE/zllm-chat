CLASS zcl_ai_repo_structure DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_search_scope,
             main_program TYPE string,
             physical_include TYPE string,
             package_name TYPE string,
           END OF ty_search_scope,
           BEGIN OF ty_node,
             kind TYPE string,
             name TYPE string,
             owner_type TYPE string,
             owner_name TYPE string,
             package_name TYPE string,
             physical_include TYPE string,
             owned TYPE abap_bool,
             relationship TYPE string,
             external_package TYPE abap_bool,
             reference_line TYPE i,
             read_source_args TYPE zcl_ai_repository=>ty_source_target,
             search_scope TYPE ty_search_scope,
           END OF ty_node,
           ty_nodes TYPE STANDARD TABLE OF ty_node WITH EMPTY KEY,
           BEGIN OF ty_result,
             status TYPE string,
             message TYPE string,
             root TYPE zcl_ai_repository=>ty_object_info,
             main_program TYPE string,
             available_node_kinds TYPE string,
             node_kind TYPE string,
             search_scope TYPE ty_search_scope,
             nodes TYPE ty_nodes,
             returned_count TYPE i,
             limited TYPE abap_bool,
             coverage_incomplete TYPE abap_bool,
             next_after_name TYPE string,
           END OF ty_result.
    CLASS-METHODS read IMPORTING root TYPE zcl_ai_repository=>ty_object_info package_name TYPE string
                                 node_kind TYPE string after_name TYPE string page_size TYPE i
                       RETURNING VALUE(result) TYPE ty_result.
  PRIVATE SECTION.
    CONSTANTS gc_candidate_limit TYPE i VALUE 80.
    TYPES ty_names TYPE SORTED TABLE OF progname WITH UNIQUE KEY table_line.
    TYPES: BEGIN OF ty_include_site,
             name TYPE progname,
             row TYPE i,
           END OF ty_include_site,
           ty_include_sites TYPE SORTED TABLE OF ty_include_site WITH UNIQUE KEY name.
    CLASS-METHODS collect_include_sites IMPORTING program TYPE progname
                                        EXPORTING sites TYPE ty_include_sites complete TYPE abap_bool.
ENDCLASS.

CLASS zcl_ai_repo_structure IMPLEMENTATION.
  METHOD read.
    result-status = 'INVALID_INPUT'.
    IF root-object_type = 'FUGR'.
      result-node_kind = 'FUNCTION'.
      result-available_node_kinds = 'FUNCTION INCLUDE SCREEN'.
    ELSEIF root-object_type = 'PROG'.
      result-node_kind = 'INCLUDE'.
      result-available_node_kinds = 'INCLUDE SCREEN'.
    ELSE.
      result-message = 'Use an exact function group or program root.'.
      RETURN.
    ENDIF.
    IF node_kind IS NOT INITIAL. result-node_kind = node_kind. ENDIF.
    DATA(cursor_chars) = COND string( WHEN result-node_kind = 'INCLUDE' THEN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$='
                                     ELSE 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$' ).
    IF ( result-node_kind <> 'INCLUDE' AND result-node_kind <> 'SCREEN'
         AND ( result-node_kind <> 'FUNCTION' OR root-object_type <> 'FUGR' ) )
      OR strlen( after_name ) > 40 OR after_name CN cursor_chars
      OR page_size <= 0 OR page_size > 40.
      result-message = 'Use a supported member category and the continuation name returned by the prior page.'.
      RETURN.
    ENDIF.
    " 调用方传入的宿主和包可能来自旧缓存。按当前身份重新核对活动根对象。
    DATA(repo) = NEW zcl_ai_repository( ).
    DATA(identity) = repo->get_object_info( VALUE #( object_type = root-object_type object_name = root-object_name package_name = package_name ) ).
    IF identity-status <> 'OK' OR lines( identity-objects ) <> 1.
      result-status = 'NOT_FOUND'. result-message = 'No readable active host program was verified.'. RETURN.
    ENDIF.
    DATA(verified) = identity-objects[ 1 ].
    IF verified-object_type <> root-object_type OR verified-source_status <> 'READABLE' OR verified-source_target-object_name IS INITIAL.
      result-status = 'NOT_FOUND'. result-message = 'No readable active host program was verified.'. RETURN.
    ENDIF.
    result-root = verified.
    result-main_program = verified-source_target-object_name.
    result-search_scope = VALUE #( main_program = result-main_program package_name = verified-package_name ).
    DATA program TYPE progname.
    DATA candidates TYPE ty_names.
    DATA includes TYPE ty_include_sites.
    DATA site TYPE ty_include_site.
    DATA cursor TYPE progname.
    program = result-main_program.
    cursor = after_name.
    DATA(fetch_size) = gc_candidate_limit + 1.
    CASE result-node_kind.
      WHEN 'FUNCTION'.
        DATA group_area TYPE enlfdir-area.
        DATA function_cursor TYPE enlfdir-funcname.
        DATA functions TYPE STANDARD TABLE OF enlfdir-funcname WITH EMPTY KEY.
        group_area = verified-object_name.
        function_cursor = after_name.
        IF after_name <> function_cursor.
          result-message = 'The function continuation name exceeds the maximum length.'. RETURN.
        ENDIF.
        SELECT funcname FROM enlfdir INTO TABLE functions UP TO fetch_size ROWS
          WHERE area = group_area AND funcname > function_cursor ORDER BY funcname.
        LOOP AT functions INTO DATA(function_name).
          INSERT CONV progname( function_name ) INTO TABLE candidates.
        ENDLOOP.
      WHEN 'INCLUDE'.
        " 源码的直接 INCLUDE 与生成索引分别核对，避免把索引关系当成直接引用。
        collect_include_sites( EXPORTING program = program
                               IMPORTING sites = includes complete = DATA(scanned_root) ).
        result-coverage_incomplete = boolc( scanned_root = abap_false ).
        SELECT edge~include INTO TABLE candidates UP TO fetch_size ROWS
          FROM d010inc AS edge INNER JOIN trdir AS entry ON entry~name = edge~include
          WHERE edge~master = program AND edge~include > cursor AND entry~subc = 'I' AND edge~include NOT LIKE '%=%'
          ORDER BY edge~include.
        LOOP AT includes INTO site WHERE name > cursor.
          INSERT site-name INTO TABLE candidates.
        ENDLOOP.
      WHEN 'SCREEN'.
        IF after_name IS NOT INITIAL AND ( strlen( after_name ) <> 4 OR after_name CN '0123456789' ).
          result-message = 'The screen continuation must contain exactly four digits.'. RETURN.
        ENDIF.
        DATA screen_cursor TYPE d020s-dnum.
        DATA screens TYPE STANDARD TABLE OF d020s-dnum WITH EMPTY KEY.
        screen_cursor = after_name.
        SELECT dnum FROM d020s INTO TABLE screens UP TO fetch_size ROWS
          WHERE prog = program AND dnum > screen_cursor ORDER BY dnum.
        LOOP AT screens INTO DATA(screen_number).
          INSERT CONV progname( screen_number ) INTO TABLE candidates.
        ENDLOOP.
    ENDCASE.

    DATA scanned TYPE i.
    DATA node TYPE ty_node.
    LOOP AT candidates INTO DATA(candidate).
      IF scanned = gc_candidate_limit.
        result-coverage_incomplete = abap_true.
        IF result-nodes IS NOT INITIAL.
          result-next_after_name = result-nodes[ lines( result-nodes ) ]-name.
          result-limited = abap_true.
        ENDIF.
        EXIT.
      ENDIF.
      ADD 1 TO scanned.
      IF result-node_kind = 'SCREEN'.
        node = VALUE #( kind = 'SCREEN' name = candidate owner_type = verified-object_type owner_name = verified-object_name
                        package_name = verified-package_name owned = abap_true relationship = 'OWNED' ).
      ELSE.
        " 编译器生成的类池成员不能通过普通 Include 入口回读。
        CHECK CONV string( candidate ) CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'.
        DATA(kind) = COND string( WHEN result-node_kind = 'FUNCTION' THEN 'FUNC' ELSE 'INCL' ).
        DATA(info) = repo->get_object_info( VALUE #( object_type = kind object_name = candidate package_name = package_name ) ).
        CHECK info-status = 'OK' AND lines( info-objects ) = 1.
        DATA(member) = info-objects[ 1 ].
        CHECK member-source_status = 'READABLE'.
        DATA(owned) = CONV abap_bool( boolc( member-owner_type = verified-owner_type AND member-owner_name = verified-owner_name ) ).
        CHECK result-node_kind <> 'FUNCTION' OR owned = abap_true.
        node = VALUE #( kind = result-node_kind name = member-object_name owner_type = member-owner_type
          owner_name = member-owner_name package_name = member-package_name physical_include = member-physical_include
          read_source_args = member-source_target owned = owned
          external_package = boolc( member-package_name <> verified-package_name ) ).
        IF result-node_kind = 'FUNCTION'.
          node-relationship = 'OWNED'.
          node-search_scope = VALUE #( main_program = result-main_program physical_include = member-physical_include
                                       package_name = member-package_name ).
        ELSE.
          node-relationship = 'INDEX_REFERENCE'.
          READ TABLE includes INTO site WITH TABLE KEY name = candidate.
          IF sy-subrc = 0.
            node-relationship = 'DIRECT_INCLUDE'.
            node-reference_line = site-row.
          ENDIF.
        ENDIF.
      ENDIF.
      " 仅使用用户可见的成员作游标，是否有下一页也由已授权的额外成员判断。
      IF lines( result-nodes ) = page_size.
        result-next_after_name = result-nodes[ page_size ]-name.
        result-limited = abap_true.
        EXIT.
      ENDIF.
      APPEND node TO result-nodes.
    ENDLOOP.

    result-returned_count = lines( result-nodes ).
    IF result-coverage_incomplete = abap_true.
      result-message = 'The bounded source or directory scan did not verify the entire scope.'.
    ELSEIF result-limited = abap_true.
      result-message = 'More visible members remain. Use the returned continuation name.'.
    ELSEIF result-nodes IS INITIAL.
      result-message = 'No further visible members in this category and package scope.'.
    ENDIF.
    result-status = COND #( WHEN result-nodes IS NOT INITIAL THEN 'OK'
      WHEN result-limited = abap_true OR result-coverage_incomplete = abap_true THEN 'SEARCH_INCOMPLETE' ELSE 'NO_MEMBERS' ).
  ENDMETHOD.

  METHOD collect_include_sites.
    CHECK zcl_ai_repository=>may_read_program( program ) = abap_true.
    DATA lines TYPE string_table.
    DATA tokens TYPE STANDARD TABLE OF stokes WITH EMPTY KEY.
    DATA statements TYPE STANDARD TABLE OF sstmnt WITH EMPTY KEY.
    " 直接扫描活动物理行，避免 READ_SOURCE 展示用行号被误当成 ABAP 标记。
    READ REPORT program INTO lines STATE 'A'.
    CHECK sy-subrc = 0.
    DATA(source_complete) = CONV abap_bool( boolc( lines( lines ) <= zcl_ai_repository=>gc_hard_max_lines ) ).
    IF source_complete IS INITIAL.
      DATA(first_omitted) = zcl_ai_repository=>gc_hard_max_lines + 1.
      DELETE lines FROM first_omitted.
    ENDIF.
    SCAN ABAP-SOURCE lines TOKENS INTO tokens STATEMENTS INTO statements WITHOUT TRMAC.
    CHECK sy-subrc <= 1.
    complete = source_complete.
    DATA in_macro TYPE abap_bool.
    LOOP AT statements INTO DATA(statement).
      DATA(first) = tokens[ statement-from ].
      IF first-str = 'DEFINE'. in_macro = abap_true. ENDIF.
      IF first-str = 'END-OF-DEFINITION'. CLEAR in_macro. ENDIF.
      CHECK in_macro IS INITIAL AND first-str = 'INCLUDE' AND statement-from < statement-to.
      DATA(operand) = tokens[ statement-from + 1 ].
      DATA(name) = operand-str.
      CHECK name <> 'TYPE' AND name <> 'STRUCTURE' AND strlen( name ) <= 40
        AND name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'.
      INSERT VALUE #( name = name row = first-row ) INTO TABLE sites.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.
