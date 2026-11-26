CLASS zcl_ai_call_hierarchy DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_input,
             object_type TYPE string, object_name TYPE string, direction TYPE string, package_name TYPE string,
             depth TYPE i, max_results TYPE i,
             main_program TYPE string, physical_include TYPE string,
             source_line TYPE i,
           END OF ty_input,
           BEGIN OF ty_node,
             id TYPE string, object_type TYPE string, object_name TYPE string, package_name TYPE string,
             physical_include TYPE string, level TYPE i, state TYPE string, source_status TYPE string,
             main_program TYPE string, source_target TYPE zcl_ai_repository=>ty_source_target,
           END OF ty_node,
           ty_nodes TYPE STANDARD TABLE OF ty_node WITH EMPTY KEY,
           BEGIN OF ty_edge,
             caller_id TYPE string, callee_id TYPE string, relation TYPE string,
             cycle TYPE abap_bool, sites TYPE zcl_ai_references=>ty_hits,
           END OF ty_edge,
           ty_edges TYPE STANDARD TABLE OF ty_edge WITH EMPTY KEY,
           BEGIN OF ty_issue,
             node_id TYPE string, reason TYPE string, count TYPE i,
           END OF ty_issue,
           ty_issues TYPE STANDARD TABLE OF ty_issue WITH EMPTY KEY,
           BEGIN OF ty_coverage,
             complete TYPE abap_bool, evidence_basis TYPE string, stop_reason TYPE string, verified_sites TYPE i, expanded_nodes TYPE i,
             issues TYPE ty_issues,
           END OF ty_coverage,
           BEGIN OF ty_result,
             status TYPE string, message TYPE string, direction TYPE string, root_id TYPE string,
             nodes TYPE ty_nodes, edges TYPE ty_edges, coverage TYPE ty_coverage,
           END OF ty_result.
    METHODS get_call_hierarchy IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    TYPES: BEGIN OF ty_scope,
             first TYPE i, last TYPE i, col_from TYPE i, col_to TYPE i, kind TYPE string, name TYPE string,
              name_row TYPE i, name_col TYPE i,
           END OF ty_scope,
           ty_scopes TYPE STANDARD TABLE OF ty_scope WITH EMPTY KEY,
           ty_tokens TYPE STANDARD TABLE OF stokes WITH EMPTY KEY,
           ty_statements TYPE STANDARD TABLE OF sstmnt WITH EMPTY KEY,
           BEGIN OF ty_unit_site,
             target TYPE zcl_ai_repository=>ty_object_info, hit TYPE zcl_ai_references=>ty_hit,
             scope_type TYPE string, scope_name TYPE string,
           END OF ty_unit_site,
           ty_unit_sites TYPE STANDARD TABLE OF ty_unit_site WITH EMPTY KEY,
           BEGIN OF ty_unit,
             source TYPE seop_source_string, tokens TYPE ty_tokens, statements TYPE ty_statements,
             scopes TYPE ty_scopes, test_ranges TYPE ty_scopes, macro_ranges TYPE ty_scopes, sites TYPE ty_unit_sites, issues TYPE ty_issues,
           END OF ty_unit.
    " 一个实例服务于一次根对象分析，跨物理源码共用活动编译器和预算。
    METHODS scan_unit IMPORTING physical TYPE progname kind TYPE string master TYPE progname package_name TYPE string OPTIONAL
                                lexical_only TYPE abap_bool DEFAULT abap_false
                      RETURNING VALUE(result) TYPE ty_unit.
    METHODS bound_type IMPORTING physical TYPE progname row TYPE i col TYPE i RETURNING VALUE(full_name) TYPE string.
  PRIVATE SECTION.
    TYPES: BEGIN OF ty_source,
             physical TYPE progname, info TYPE zcl_ai_repository=>ty_object_info, source TYPE seop_source_string,
             scopes TYPE ty_scopes, tokens TYPE ty_tokens, statements TYPE ty_statements, issue TYPE string,
           END OF ty_source,
           ty_sources TYPE HASHED TABLE OF ty_source WITH UNIQUE KEY physical,
           BEGIN OF ty_identity,
             kind TYPE string, name TYPE string, info TYPE zcl_ai_repository=>ty_object_info,
           END OF ty_identity,
           BEGIN OF ty_compiler,
             master TYPE progname, instance TYPE REF TO cl_abap_compiler, issue TYPE string,
           END OF ty_compiler,
           BEGIN OF ty_class_role,
             name TYPE string, role TYPE string,
            END OF ty_class_role,
            BEGIN OF ty_local_binding,
              full_name TYPE string, node TYPE ty_node,
            END OF ty_local_binding.
    DATA repo TYPE REF TO zcl_ai_repository.
    DATA refs TYPE REF TO zcl_ai_references.
    DATA identities TYPE HASHED TABLE OF ty_identity WITH UNIQUE KEY kind name.
    DATA sources TYPE ty_sources.
    DATA compilers TYPE HASHED TABLE OF ty_compiler WITH UNIQUE KEY master.
    DATA local_bindings TYPE HASHED TABLE OF ty_local_binding WITH UNIQUE KEY full_name.
    DATA graph TYPE ty_result.
    DATA options TYPE ty_input.
    DATA current TYPE ty_node.
    DATA binding_queries TYPE i.
    DATA source_lines TYPE i.
    DATA halted TYPE abap_bool.
    DATA unit_master TYPE progname.
    DATA unit_doc TYPE REF TO ty_source.
    DATA unit_sites TYPE ty_unit_sites.
    DATA unit_tests TYPE ty_scopes.
    DATA unit_skipped TYPE ty_scopes.
    DATA unit_site_count TYPE i.
    DATA unit_type_checks TYPE i.
    DATA unit_compiler TYPE ty_compiler.
    DATA unit_compiler_ready TYPE abap_bool.
    DATA role_by_class TYPE HASHED TABLE OF ty_class_role WITH UNIQUE KEY name.
    DATA role_queue TYPE STANDARD TABLE OF progname WITH EMPTY KEY.
    DATA role_next TYPE i.
    METHODS remember_classes IMPORTING doc TYPE ty_source.
    METHODS class_role IMPORTING name TYPE string RETURNING VALUE(role) TYPE string.
    METHODS test_ranges IMPORTING doc TYPE ty_source RETURNING VALUE(ranges) TYPE ty_scopes.
    METHODS macro_ranges IMPORTING doc TYPE ty_source RETURNING VALUE(ranges) TYPE ty_scopes.
    METHODS is_skipped IMPORTING row TYPE i col TYPE i RETURNING VALUE(yes) TYPE abap_bool.
    METHODS collect_type IMPORTING doc TYPE ty_source ref TYPE scr_ref target TYPE zcl_ai_repository=>ty_object_info.
    METHODS identify IMPORTING kind TYPE string name TYPE string RETURNING VALUE(info) TYPE zcl_ai_repository=>ty_object_info.
    METHODS node_for IMPORTING info TYPE zcl_ai_repository=>ty_object_info RETURNING VALUE(node) TYPE ty_node.
    METHODS load_source IMPORTING physical TYPE progname kind TYPE string RETURNING VALUE(doc) TYPE REF TO ty_source.
    METHODS outline IMPORTING doc TYPE ty_source RETURNING VALUE(scopes) TYPE ty_scopes.
    METHODS owner_at IMPORTING doc TYPE ty_source hit TYPE zcl_ai_references=>ty_hit
      main TYPE progname OPTIONAL RETURNING VALUE(node) TYPE ty_node.
    METHODS local_node IMPORTING doc TYPE ty_source block TYPE ty_scope main TYPE progname
      RETURNING VALUE(node) TYPE ty_node.
    METHODS local_full_name IMPORTING node TYPE ty_node RETURNING VALUE(full) TYPE string.
    METHODS local_target IMPORTING ctx TYPE ty_compiler full TYPE string RETURNING VALUE(node) TYPE ty_node.
    METHODS local_caller IMPORTING doc TYPE ty_source block TYPE ty_scope RETURNING VALUE(node) TYPE ty_node.
    METHODS local_root RETURNING VALUE(node) TYPE ty_node.
    METHODS incoming.
    METHODS incoming_local.
    METHODS outgoing.
    METHODS compiler_for IMPORTING doc TYPE ty_source RETURNING VALUE(context) TYPE ty_compiler.
    METHODS method_calls IMPORTING doc TYPE ty_source block TYPE ty_scope.
    METHODS classic_calls IMPORTING doc TYPE ty_source block TYPE ty_scope.
    METHODS add_site IMPORTING other TYPE ty_node hit TYPE zcl_ai_references=>ty_hit.
    METHODS closes_cycle IMPORTING caller TYPE string callee TYPE string RETURNING VALUE(yes) TYPE abap_bool.
    METHODS issue IMPORTING reason TYPE string amount TYPE i DEFAULT 1.
ENDCLASS.

CLASS zcl_ai_call_hierarchy IMPLEMENTATION.
  METHOD get_call_hierarchy.
    CLEAR: graph, identities, sources, compilers, local_bindings, halted, current, binding_queries, source_lines,
           unit_master, unit_doc, unit_sites, unit_tests, unit_skipped, unit_site_count, unit_type_checks, unit_compiler, unit_compiler_ready,
           role_by_class, role_queue, role_next.
    repo = NEW #( ). refs = NEW #( ). options = input.
    options-direction = to_upper( condense( input-direction ) ).
    options-object_type = to_upper( condense( input-object_type ) ).
    options-package_name = to_upper( condense( input-package_name ) ).
    options-main_program = to_upper( condense( input-main_program ) ).
    options-physical_include = to_upper( condense( input-physical_include ) ).
    IF options-depth = 0. options-depth = 1. ENDIF.
    IF options-max_results = 0. options-max_results = 20. ENDIF.
    graph-direction = options-direction.
    graph-status = 'INVALID_INPUT'.
    IF ( options-direction <> 'INCOMING' AND options-direction <> 'OUTGOING' )
       OR options-depth < 1 OR options-depth > 2 OR options-max_results < 1 OR options-max_results > 100
        OR strlen( options-package_name ) > 30 OR options-package_name CA '*+?% '
        OR ( input-object_name IS INITIAL AND ( options-object_type <> 'LOCAL_METH' OR options-source_line <= 0 ) )
        OR options-source_line < 0.
      graph-message = 'Choose INCOMING or OUTGOING, an exact object and caller package, depth 1..2 and max_results 1..100.'.
      result = graph. RETURN.
    ENDIF.
    IF options-object_type <> 'METH' AND options-object_type <> 'FUNC'
        AND options-object_type <> 'LOCAL_METH'
       AND NOT ( options-object_type = 'PROG' AND options-direction = 'INCOMING' ).
      graph-status = 'UNSUPPORTED'. graph-message = 'Use METH, LOCAL_METH, FUNC, or INCOMING for an executable PROG.'.
      result = graph. RETURN.
    ENDIF.
    DATA node TYPE ty_node.
    IF options-object_type = 'LOCAL_METH'.
      node = local_root( ).
      IF node IS INITIAL. result = graph. RETURN. ENDIF.
      graph-status = 'OK'.
      graph-coverage-evidence_basis = 'VISIBLE_ACTIVE_COMPILER_AND_SOURCE'.
    ELSE.
      DATA(identity) = repo->get_object_info( VALUE #( object_type = options-object_type object_name = input-object_name ) ).
      graph-status = identity-status. graph-message = identity-message.
      IF graph-status <> 'OK'. result = graph. RETURN. ENDIF.
      DATA(root) = identity-objects[ 1 ].
      IF root-object_type = 'PROG'.
        DATA subc TYPE trdir-subc.
        SELECT SINGLE subc INTO subc FROM trdir WHERE name = root-object_name.
        IF subc <> '1'. graph-status = 'UNSUPPORTED'. graph-message = 'SUBMIT requires an executable report.'. result = graph. RETURN. ENDIF.
      ENDIF.
      IF options-direction = 'INCOMING'. graph-coverage-evidence_basis = 'VISIBLE_ACTIVE_INDEX_AND_SOURCE'.
      ELSE. graph-coverage-evidence_basis = 'VISIBLE_ACTIVE_CALLER_SOURCE'. ENDIF.
      node = node_for( root ).
    ENDIF.
    graph-root_id = node-id.
    APPEND node TO graph-nodes.
    " 广度优先，同一节点只展开一次；边始终按实际 caller -> callee 存放。
    DATA idx TYPE i.
    WHILE idx < lines( graph-nodes ) AND halted IS INITIAL.
      ADD 1 TO idx. current = graph-nodes[ idx ].
      IF current-state IS INITIAL.
        IF current-level >= options-depth. current-state = 'DEPTH_REACHED'.
        ELSEIF current-object_type <> 'METH' AND current-object_type <> 'FUNC' AND current-object_type <> 'PROG'
            AND NOT ( current-object_type = 'LOCAL_METH' AND current-main_program IS NOT INITIAL ).
          current-state = 'LOCAL_LEAF'.
        ELSEIF options-direction = 'OUTGOING' AND options-package_name IS NOT INITIAL AND current-package_name <> options-package_name.
          current-state = 'PACKAGE_BOUNDARY'.
        ELSEIF options-direction = 'OUTGOING' AND current-physical_include IS INITIAL.
          IF current-source_status = 'DECLARATION_ONLY'.
            current-state = 'DECLARATION_ONLY'.
          ELSE.
            current-state = 'SOURCE_UNAVAILABLE'. issue( current-state ).
          ENDIF.
        ELSEIF current-object_type = 'PROG' AND options-direction = 'OUTGOING'. current-state = 'REPORT_LEAF'.
        ELSEIF graph-coverage-expanded_nodes >= 12.
          current-state = 'NODE_LIMIT'. issue( current-state ). halted = abap_true.
        ELSE.
          current-state = 'EXPANDED'. ADD 1 TO graph-coverage-expanded_nodes.
          IF options-direction = 'INCOMING'. incoming( ). ELSE. outgoing( ). ENDIF.
        ENDIF.
      ENDIF.
      graph-nodes[ idx ]-state = current-state.
    ENDWHILE.
    LOOP AT graph-nodes ASSIGNING FIELD-SYMBOL(<node>) WHERE state IS INITIAL.
      IF <node>-level >= options-depth. <node>-state = 'DEPTH_REACHED'. ELSE. <node>-state = 'BUDGET_LIMIT'. ENDIF.
    ENDLOOP.
    IF graph-coverage-issues IS INITIAL.
      graph-coverage-complete = abap_true. graph-coverage-stop_reason = 'REQUESTED_SCOPE_EXHAUSTED'.
    ELSEIF graph-coverage-stop_reason IS INITIAL. graph-coverage-stop_reason = 'PARTIAL'. ENDIF.
    result = graph.
  ENDMETHOD.

  METHOD identify.
    READ TABLE identities ASSIGNING FIELD-SYMBOL(<id>) WITH TABLE KEY kind = kind name = name.
    IF sy-subrc = 0. info = <id>-info. RETURN. ENDIF.
    IF lines( identities ) >= 512. issue( 'OBJECT_LOOKUP_LIMIT' ). RETURN. ENDIF.
    DATA(found) = repo->get_object_info( VALUE #( object_type = kind object_name = name ) ).
    IF found-status = 'OK'. info = found-objects[ 1 ]. ENDIF.
    INSERT VALUE #( kind = kind name = name info = info ) INTO TABLE identities.
  ENDMETHOD.

  METHOD scan_unit.
    IF repo IS NOT BOUND OR unit_master <> master OR options-package_name <> package_name.
      CLEAR: identities, sources, compilers, local_bindings, binding_queries, source_lines, unit_type_checks, unit_site_count,
             role_by_class, role_queue, role_next.
      repo = NEW #( ). options-package_name = package_name.
    ENDIF.
    CLEAR: graph, current, unit_sites, unit_tests, unit_skipped, halted, unit_doc, unit_compiler, unit_compiler_ready.
    unit_master = master. current-id = physical.
    IF master IS INITIAL OR physical IS INITIAL OR ( kind <> 'PROG' AND kind <> 'INCL' ).
      issue( 'INVALID_SOURCE_CONTEXT' ).
    ELSE.
      unit_doc = load_source( physical = physical kind = kind ).
      IF unit_doc IS BOUND.
        IF unit_doc->issue IS NOT INITIAL.
          issue( unit_doc->issue ).
        ELSE.
          result-source = unit_doc->source. result-tokens = unit_doc->tokens.
          result-statements = unit_doc->statements. result-scopes = unit_doc->scopes.
          unit_tests = test_ranges( unit_doc->* ). result-test_ranges = unit_tests.
          unit_skipped = unit_tests. result-macro_ranges = macro_ranges( unit_doc->* ).
          APPEND LINES OF result-macro_ranges TO unit_skipped.
          " SQL 上下文只需要活动源码、语句坐标和作用域，跳过调用关系编译。
          IF lexical_only IS INITIAL AND unit_doc->tokens IS NOT INITIAL.
            DATA(first) = unit_doc->tokens[ 1 ].
            DATA(last) = unit_doc->tokens[ lines( unit_doc->tokens ) ].
            DATA(block) = VALUE ty_scope( first = first-row col_from = first-col last = last-row col_to = last-col + strlen( last-str ) ).
            classic_calls( doc = unit_doc->* block = block ).
            IF halted IS INITIAL. method_calls( doc = unit_doc->* block = block ). ENDIF.
          ENDIF.
        ENDIF.
      ENDIF.
    ENDIF.
    result-sites = unit_sites. result-issues = graph-coverage-issues.
  ENDMETHOD.

  METHOD test_ranges.
    " 实现和定义可分布在不同 Include。无法取得定义时保守跳过实现并报告覆盖缺口。
    remember_classes( doc ).
    DATA block TYPE ty_scope.
    LOOP AT doc-statements INTO DATA(st).
      CHECK st-from > 0 AND st-to >= st-from.
      DATA(first) = doc-tokens[ st-from ].
      IF first-str = 'CLASS' AND st-to >= st-from + 2.
        DATA(name) = doc-tokens[ st-from + 1 ]-str.
        DATA(section) = doc-tokens[ st-from + 2 ]-str.
        IF section = 'DEFINITION' AND st-to > st-from + 2.
          DATA(next_word) = doc-tokens[ st-from + 3 ]-str.
          IF next_word = 'DEFERRED' OR next_word = 'LOAD' OR next_word = 'LOCAL'. CONTINUE. ENDIF.
        ENDIF.
        CHECK section = 'DEFINITION' OR section = 'IMPLEMENTATION'.
        DATA(role) = class_role( name ).
        IF role = 'LIVE'. CONTINUE. ENDIF.
        IF role IS INITIAL. issue( 'LOCAL_CLASS_DECLARATION_UNVERIFIED' ). ENDIF.
        block = VALUE #( first = first-row col_from = first-col name = name ).
      ELSEIF first-str = 'ENDCLASS' AND block IS NOT INITIAL.
        DATA(last) = doc-tokens[ st-to ].
        block-last = last-row. block-col_to = last-col + strlen( last-str ) + 1.
        APPEND block TO ranges. CLEAR block.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD remember_classes.
    LOOP AT doc-statements INTO DATA(st).
      CHECK st-to >= st-from + 2 AND st-from > 0.
      CHECK doc-tokens[ st-from ]-str = 'CLASS' AND doc-tokens[ st-from + 2 ]-str = 'DEFINITION'.
      IF st-to > st-from + 2.
        DATA(next_word) = doc-tokens[ st-from + 3 ]-str.
        IF next_word = 'DEFERRED' OR next_word = 'LOAD' OR next_word = 'LOCAL'. CONTINUE. ENDIF.
      ENDIF.
      DATA(item) = VALUE ty_class_role( name = doc-tokens[ st-from + 1 ]-str role = 'LIVE' ).
      DATA(previous) = CONV string( '' ).
      LOOP AT doc-tokens INTO DATA(t) FROM st-from TO st-to.
        IF previous = 'FOR' AND t-str = 'TESTING'. item-role = 'TEST'. EXIT. ENDIF.
        previous = t-str.
      ENDLOOP.
      INSERT item INTO TABLE role_by_class.
    ENDLOOP.
  ENDMETHOD.

  METHOD class_role.
    READ TABLE role_by_class INTO DATA(found) WITH TABLE KEY name = name.
    IF sy-subrc = 0. role = found-role. RETURN. ENDIF.
    " 只有遇到跨物理源的本地实现才追查定义。只沿根的真实 INCLUDE 语句读取已授权活动源码。
    IF role_queue IS INITIAL. APPEND unit_master TO role_queue. ENDIF.
    WHILE role_next < lines( role_queue ) AND role_next < 64.
      ADD 1 TO role_next.
      DATA(physical) = role_queue[ role_next ].
      DATA(kind) = CONV string( 'INCL' ).
      IF physical = unit_master. kind = 'PROG'. ENDIF.
      DATA(part) = load_source( physical = physical kind = kind ).
      IF part IS NOT BOUND. CONTINUE. ENDIF.
      IF part->issue IS NOT INITIAL. CONTINUE. ENDIF.
      remember_classes( part->* ).
      LOOP AT part->statements INTO DATA(st) WHERE type = 'I'.
        CHECK st-from > 0 AND st-to > st-from AND part->tokens[ st-from ]-str = 'INCLUDE'.
        DATA(child) = CONV progname( part->tokens[ st-from + 1 ]-str ).
        IF lines( role_queue ) < 128 AND child <> 'TYPE' AND child <> 'STRUCTURE'
           AND NOT line_exists( role_queue[ table_line = child ] ). APPEND child TO role_queue. ENDIF.
      ENDLOOP.
      READ TABLE role_by_class INTO found WITH TABLE KEY name = name.
      IF sy-subrc = 0. role = found-role. RETURN. ENDIF.
    ENDWHILE.
  ENDMETHOD.

  METHOD macro_ranges.
    " 扫描器已识别的宏体/宏调用以及 WITHOUT TRMAC 下的未知语句，不用于证明静态目标。
    DATA block TYPE ty_scope.
    LOOP AT doc-statements INTO DATA(st).
      CHECK st-from > 0 AND st-to >= st-from.
      DATA(first) = doc-tokens[ st-from ]. DATA(last) = doc-tokens[ st-to ].
      IF first-str = 'DEFINE'. block = VALUE #( first = first-row col_from = first-col ). ENDIF.
      IF block IS NOT INITIAL.
        IF first-str = 'END-OF-DEFINITION' OR last-str = 'END-OF-DEFINITION'.
          block-last = last-row. block-col_to = last-col + strlen( last-str ) + 1.
          APPEND block TO ranges. CLEAR block.
        ENDIF.
      ELSEIF st-type = 'D' OR st-type = 'R' OR st-type = 'M' OR st-type = 'U'.
        APPEND VALUE #( first = first-row col_from = first-col last = last-row col_to = last-col + strlen( last-str ) + 1 ) TO ranges.
        IF is_skipped( row = first-row col = CONV i( first-col ) ) IS INITIAL.
          IF st-type = 'U'. issue( 'UNCLASSIFIED_STATEMENT' ).
          ELSEIF st-type <> 'M'. issue( 'MACRO_NOT_EXPANDED' ). ENDIF.
        ENDIF.
      ENDIF.
    ENDLOOP.
    IF block IS NOT INITIAL.
      block-last = lines( doc-source ). block-col_to = 2147483647. APPEND block TO ranges.
      issue( 'MACRO_RANGE_UNAVAILABLE' ).
    ENDIF.
  ENDMETHOD.

  METHOD is_skipped.
    LOOP AT unit_skipped INTO DATA(r) WHERE first <= row AND last >= row.
      IF row = r-first AND col < r-col_from. CONTINUE. ENDIF.
      IF row = r-last AND col > r-col_to. CONTINUE. ENDIF.
      yes = abap_true. RETURN.
    ENDLOOP.
  ENDMETHOD.

  METHOD bound_type.
    " 对外传入的列号与 READ_SOURCE 证据一致，从 1 开始。仅查询刚从活动版本获准读取的源码。
    CHECK unit_doc IS BOUND AND unit_doc->physical = physical AND unit_doc->issue IS INITIAL.
    CHECK row > 0 AND row <= lines( unit_doc->source ) AND col > 0.
    ADD 1 TO unit_type_checks. CHECK unit_type_checks <= 4096.
    IF unit_compiler_ready IS INITIAL.
      unit_compiler = compiler_for( unit_doc->* ). unit_compiler_ready = abap_true.
    ENDIF.
    CHECK unit_compiler-instance IS BOUND AND unit_compiler-issue IS INITIAL.
    DATA: error TYPE abap_bool, abort TYPE abap_bool.
    unit_compiler-instance->get_full_name_for_position( EXPORTING p_include = physical p_line = row p_column = col - 1
      IMPORTING p_full_name = full_name p_error = error p_abort = abort EXCEPTIONS OTHERS = 1 ).
    IF sy-subrc <> 0 OR error = abap_true OR abort = abap_true. CLEAR full_name. ENDIF.
  ENDMETHOD.

  METHOD node_for.
    CHECK info IS NOT INITIAL.
    MOVE-CORRESPONDING info TO node.
    node-id = info-object_type && ':' && info-object_name.
    IF node-object_type = 'PROG'. node-physical_include = info-object_name. ENDIF.
  ENDMETHOD.

  METHOD issue.
    CHECK reason IS NOT INITIAL.
    READ TABLE graph-coverage-issues ASSIGNING FIELD-SYMBOL(<i>) WITH KEY node_id = current-id reason = reason.
    IF sy-subrc = 0. ADD amount TO <i>-count.
    ELSE. APPEND VALUE #( node_id = current-id reason = reason count = amount ) TO graph-coverage-issues. ENDIF.
  ENDMETHOD.

  METHOD load_source.
    READ TABLE sources REFERENCE INTO doc WITH TABLE KEY physical = physical.
    IF sy-subrc = 0. RETURN. ENDIF.
    IF lines( sources ) >= 64. issue( 'SOURCE_CONTEXT_LIMIT' ). RETURN. ENDIF.
    INSERT VALUE #( physical = physical ) INTO TABLE sources REFERENCE INTO doc.
    doc->info = identify( kind = kind name = CONV #( physical ) ).
    IF doc->info IS INITIAL OR ( options-package_name IS NOT INITIAL AND doc->info-package_name <> options-package_name ).
      doc->issue = 'SOURCE_NOT_VISIBLE_IN_PACKAGE'. RETURN.
    ENDIF.
    READ REPORT physical INTO doc->source STATE 'A'.
    IF sy-subrc <> 0. doc->issue = 'ACTIVE_SOURCE_UNAVAILABLE'. RETURN. ENDIF.
    IF lines( doc->source ) > 50000. CLEAR doc->source. doc->issue = 'SOURCE_LINE_LIMIT'. RETURN. ENDIF.
    IF source_lines + lines( doc->source ) > 100000. CLEAR doc->source. doc->issue = 'SOURCE_BUDGET'. RETURN. ENDIF.
    source_lines = source_lines + lines( doc->source ).
    SCAN ABAP-SOURCE doc->source TOKENS INTO doc->tokens STATEMENTS INTO doc->statements WITHOUT TRMAC.
    IF sy-subrc > 1. doc->issue = 'SCAN_FAILURE'. RETURN. ENDIF.
    doc->scopes = outline( doc->* ).
  ENDMETHOD.

  METHOD outline.
    DATA: cls TYPE string, block TYPE ty_scope, macro TYPE abap_bool.
    LOOP AT doc-statements INTO DATA(st).
      CHECK st-from > 0 AND st-to >= st-from.
      DATA(first) = doc-tokens[ st-from ]. DATA(last) = doc-tokens[ st-to ].
      IF first-str = 'DEFINE'.
        macro = abap_true. IF last-str = 'END-OF-DEFINITION'. CLEAR macro. ENDIF. CONTINUE.
      ENDIF.
      IF first-str = 'END-OF-DEFINITION'. CLEAR macro. CONTINUE. ENDIF.
      CHECK macro IS INITIAL.
      CASE first-str.
        WHEN 'CLASS'.
          IF last-str = 'IMPLEMENTATION' AND st-to >= st-from + 2. cls = doc-tokens[ st-from + 1 ]-str. ENDIF.
        WHEN 'ENDCLASS'. CLEAR cls.
        WHEN 'METHOD' OR 'FUNCTION' OR 'FORM'.
          CHECK st-to > st-from.
          CLEAR block. block-first = first-row. block-col_from = first-col.
          DATA(name_token) = doc-tokens[ st-from + 1 ].
          block-name = name_token-str.
          block-name_row = name_token-row. block-name_col = name_token-col.
          CASE first-str.
            WHEN 'METHOD'.
              IF cls IS NOT INITIAL. block-kind = 'LOCAL_METH'. block-name = cls && '=>' && block-name.
              ELSEIF doc-info-owner_type = 'CLAS'. block-kind = 'METH'. block-name = doc-info-owner_name && '=>' && block-name.
              ELSE. block-kind = 'UNKNOWN'. ENDIF.
            WHEN 'FUNCTION'. block-kind = 'FUNC'.
            WHEN 'FORM'. block-kind = 'FORM'.
          ENDCASE.
        WHEN 'ENDMETHOD' OR 'ENDFUNCTION' OR 'ENDFORM'.
          IF block-kind IS NOT INITIAL.
            block-last = last-row. block-col_to = last-col + strlen( last-str ).
            APPEND block TO scopes. CLEAR block.
          ENDIF.
      ENDCASE.
    ENDLOOP.
  ENDMETHOD.

  METHOD owner_at.
    LOOP AT doc-scopes INTO DATA(block) WHERE first <= hit-operand_line AND last >= hit-operand_line.
      IF hit-operand_line = block-first AND hit-operand_column <= block-col_from. CONTINUE. ENDIF.
      IF hit-operand_line = block-last AND hit-operand_column > block-col_to. CONTINUE. ENDIF.
      IF block-kind = 'FUNC' OR block-kind = 'METH'.
        DATA(info) = identify( kind = block-kind name = block-name ).
        IF info-physical_include = doc-physical. node = node_for( info ). ENDIF.
      ELSEIF block-kind = 'LOCAL_METH' OR block-kind = 'FORM'.
        node = local_node( doc = doc block = block main = main ).
      ELSEIF block-kind = 'UNKNOWN' AND main IS NOT INITIAL.
        node = local_caller( doc = doc block = block ).
      ENDIF.
      RETURN.
    ENDLOOP.
    IF doc-info-object_type = 'PROG'.
      DATA subc TYPE trdir-subc.
      SELECT SINGLE subc INTO subc FROM trdir WHERE name = doc-physical.
      IF subc = '1'. node = node_for( doc-info ). ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD local_node.
    node-object_type = block-kind.
    node-object_name = block-name.
    node-physical_include = doc-physical.
    node-package_name = doc-info-package_name.
    node-main_program = main.
    node-source_status = 'READABLE'.
    node-id = |{ block-kind }:{ doc-physical }:{ block-name }|.
    node-source_target = doc-info-source_target.
    node-source_target-start_line = block-first.
    node-source_target-end_line = block-last.
    node-source_target-max_lines = 120.
  ENDMETHOD.

  METHOD local_full_name.
    DATA: owner TYPE string, name TYPE string, iface TYPE string, member TYPE string.
    SPLIT node-object_name AT '=>' INTO owner name.
    IF name CS '~'.
      SPLIT name AT '~' INTO iface member.
      full = '\PR:' && node-main_program && '\TY:' && owner && '\IN:' && iface && '\ME:' && member.
    ELSE.
      full = '\PR:' && node-main_program && '\TY:' && owner && '\ME:' && name.
    ENDIF.
  ENDMETHOD.

  METHOD local_target.
    DATA: master TYPE string, owner TYPE string, qualifier TYPE string, iface TYPE string, member TYPE string.
    FIND REGEX '^\\PR:([^\\]+)\\TY:([^\\]+)(\\IN:([^\\]+))?\\ME:([^\\]+)$' IN full
      SUBMATCHES master owner qualifier iface member.
    CHECK sy-subrc = 0 AND master = ctx-master AND ctx-instance IS BOUND.
    READ TABLE local_bindings INTO DATA(cached) WITH TABLE KEY full_name = full.
    IF sy-subrc = 0. node = cached-node. RETURN. ENDIF.
    IF iface IS NOT INITIAL. member = iface && '~' && member. ENDIF.
    DATA(name) = owner && '=>' && member.
    DATA: definitions TYPE scr_refs, error TYPE abap_bool, abort TYPE abap_bool.
    ADD 1 TO binding_queries.
    IF binding_queries > 192. issue( 'BINDING_LIMIT' ). RETURN. ENDIF.
    ctx-instance->get_single_ref( EXPORTING p_full_name = full p_grade = cl_abap_compiler=>grade_definition
      IMPORTING p_result = definitions p_error = error p_abort = abort EXCEPTIONS OTHERS = 1 ).
    IF sy-subrc <> 0 OR error = abap_true OR abort = abap_true. RETURN. ENDIF.
    " 编译器也返回 METHODS 声明。必须在活动源码中核对 METHOD 到 ENDMETHOD 的实现区间。
    LOOP AT definitions INTO DATA(ref) WHERE tag = 'ME'.
      CHECK ref-statement IS BOUND AND ref-statement->source_info IS BOUND.
      DATA(physical) = CONV progname( ref-statement->source_info->name ).
      DATA(kind) = COND string( WHEN physical = ctx-master THEN 'PROG' ELSE 'INCL' ).
      DATA(part) = load_source( physical = physical kind = kind ).
      CHECK part IS BOUND AND part->issue IS INITIAL.
      READ TABLE part->scopes INTO DATA(block) WITH KEY kind = 'LOCAL_METH' name = name first = ref-line.
      IF sy-subrc <> 0.
        " 函数组常把 CLASS IMPLEMENTATION 与 METHOD 正文拆到不同 Include。
        " 此时用编译器的定义引用和物理方法区间共同确认类归属。
        READ TABLE part->scopes INTO block WITH KEY kind = 'UNKNOWN' name = member first = ref-line.
        CHECK sy-subrc = 0.
        block-kind = 'LOCAL_METH'. block-name = name.
      ENDIF.
      IF node IS NOT INITIAL AND node-physical_include <> physical.
        CLEAR node. issue( 'LOCAL_IMPLEMENTATION_AMBIGUOUS' ). EXIT.
      ENDIF.
      node = local_node( doc = part->* block = block main = ctx-master ).
    ENDLOOP.
    INSERT VALUE #( full_name = full node = node ) INTO TABLE local_bindings.
  ENDMETHOD.

  METHOD local_caller.
    DATA(ctx) = compiler_for( doc ).
    CHECK ctx-instance IS BOUND AND ctx-issue IS INITIAL AND block-name_row > 0.
    DATA: full TYPE string, error TYPE abap_bool, abort TYPE abap_bool.
    ctx-instance->get_full_name_for_position( EXPORTING p_include = doc-physical
      p_line = block-name_row p_column = block-name_col
      IMPORTING p_full_name = full p_error = error p_abort = abort EXCEPTIONS OTHERS = 1 ).
    CHECK sy-subrc = 0 AND error IS INITIAL AND abort IS INITIAL.
    node = local_target( ctx = ctx full = full ).
    IF node-physical_include <> doc-physical OR node-source_target-start_line <> block-first. CLEAR node. ENDIF.
  ENDMETHOD.

  METHOD local_root.
    options-object_name = to_upper( condense( options-object_name ) ).
    DATA name TYPE string.
    name = options-object_name.
    IF options-main_program IS INITIAL OR options-physical_include IS INITIAL
        OR strlen( options-main_program ) > 40 OR strlen( options-physical_include ) > 40
        OR options-main_program CA '*+?% ' OR options-physical_include CA '*+?% '.
      graph-message = 'LOCAL_METH requires the exact main program and physical Include.'.
      RETURN.
    ENDIF.
    IF name IS NOT INITIAL.
      FIND REGEX '^[A-Z0-9_/]+=>[A-Z0-9_/]+(~[A-Z0-9_/]+)?$' IN name.
      IF sy-subrc <> 0. graph-message = 'Use LOCAL_CLASS=>METHOD for a local method.'. RETURN. ENDIF.
    ENDIF.
    DATA(physical) = CONV progname( options-physical_include ).
    DATA(lv_master) = CONV progname( options-main_program ).
    IF physical <> lv_master.
      SELECT SINGLE include INTO physical FROM d010inc WHERE master = lv_master AND include = physical.
      IF sy-subrc <> 0.
        graph-status = 'CONTEXT_UNAVAILABLE'. graph-message = 'SOURCE_OUTSIDE_COMPILER_CONTEXT'. RETURN.
      ENDIF.
    ENDIF.
    DATA(kind) = COND string( WHEN options-main_program = options-physical_include THEN 'PROG' ELSE 'INCL' ).
    DATA(doc) = load_source( physical = physical kind = kind ).
    IF doc IS NOT BOUND OR doc->issue IS NOT INITIAL.
      graph-status = 'SOURCE_UNAVAILABLE'. graph-message = 'The local method source is unavailable in this scope.'. RETURN.
    ENDIF.
    current-main_program = options-main_program.
    current-object_name = name.
    DATA(ctx) = compiler_for( doc->* ).
    IF ctx-issue IS NOT INITIAL.
      graph-status = 'CONTEXT_UNAVAILABLE'. graph-message = ctx-issue. RETURN.
    ENDIF.
    IF options-source_line > 0.
      LOOP AT doc->scopes INTO DATA(block)
           WHERE first <= options-source_line AND last >= options-source_line
             AND ( kind = 'LOCAL_METH' OR kind = 'UNKNOWN' ).
        DATA candidate TYPE ty_node.
        IF block-kind = 'LOCAL_METH'.
          candidate = local_node( doc = doc->* block = block main = ctx-master ).
        ELSE.
          candidate = local_caller( doc = doc->* block = block ).
        ENDIF.
        CHECK candidate IS NOT INITIAL AND ( name IS INITIAL OR name = candidate-object_name ).
        IF node IS NOT INITIAL.
          CLEAR node. graph-status = 'AMBIGUOUS'.
          graph-message = 'Multiple method scopes share this line. Supply the exact method name.'. RETURN.
        ENDIF.
        node = candidate.
      ENDLOOP.
    ELSE.
      READ TABLE doc->scopes INTO block WITH KEY kind = 'LOCAL_METH' name = name.
      IF sy-subrc = 0.
        node = local_node( doc = doc->* block = block main = ctx-master ).
      ELSE.
        node = local_target( ctx = ctx full = local_full_name( current ) ).
      ENDIF.
    ENDIF.
    IF node IS INITIAL OR node-physical_include <> physical.
      CLEAR node. graph-status = 'NOT_FOUND'.
      graph-message = 'No verified local method implementation in the specified physical Include.'.
    ENDIF.
  ENDMETHOD.

  METHOD incoming.
    IF current-object_type = 'LOCAL_METH'. incoming_local( ). RETURN. ENDIF.
    " 引用工具已经验证了可见性、活动版本、操作数位置和绑定。
    DATA(found) = refs->find_references( VALUE #( object_type = current-object_type object_name = current-object_name
      package_name = options-package_name max_results = options-max_results ) ).
    IF found-status <> 'OK'. issue( found-status ). RETURN. ENDIF.
    IF found-coverage-complete IS INITIAL. issue( found-coverage-stop_reason ). ENDIF.
    LOOP AT found-index_only INTO DATA(unverified). issue( unverified-reason ). ENDLOOP.
    LOOP AT found-references INTO DATA(site).
      DATA(doc) = load_source( physical = CONV #( site-caller_name ) kind = site-caller_type ).
      IF doc IS NOT BOUND. CONTINUE. ENDIF.
      IF doc->issue IS NOT INITIAL. issue( doc->issue ). CONTINUE. ENDIF.
      DATA(owner) = owner_at( doc = doc->* hit = site ).
      IF owner IS INITIAL.
        issue( 'CALLER_SCOPE_UNRESOLVED' ).
        owner-object_type = 'UNRESOLVED_CALLER'. owner-object_name = site-caller_name.
        owner-physical_include = site-caller_name. owner-package_name = site-package_name.
        owner-id = 'UNRESOLVED_CALLER:' && site-caller_name. owner-state = 'CALLER_SCOPE_UNRESOLVED'.
      ENDIF.
      add_site( other = owner hit = site ).
      IF halted = abap_true. EXIT. ENDIF.
    ENDLOOP.
    IF found-coverage-stop_reason = 'RESULT_LIMIT'.
      graph-coverage-stop_reason = 'RESULT_LIMIT'.
      IF graph-coverage-verified_sites >= options-max_results. halted = abap_true. ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD incoming_local.
    DATA(physical) = CONV progname( current-physical_include ).
    DATA(kind) = COND string( WHEN current-physical_include = current-main_program THEN 'PROG' ELSE 'INCL' ).
    DATA(target_doc) = load_source( physical = physical kind = kind ).
    IF target_doc IS NOT BOUND OR target_doc->issue IS NOT INITIAL. issue( 'SOURCE_UNAVAILABLE' ). RETURN. ENDIF.
    DATA(ctx) = compiler_for( target_doc->* ).
    IF ctx-issue IS NOT INITIAL. issue( ctx-issue ). RETURN. ENDIF.
    " 对接口声明的调用不能扩展为必然进入某个本地实现。
    IF current-object_name CS '~'. issue( 'INTERFACE_IMPLEMENTATION_BINDING_UNAVAILABLE' ). ENDIF.
    DATA: occurrences TYPE scr_refs, error TYPE abap_bool, abort TYPE abap_bool.
    ADD 1 TO binding_queries.
    IF binding_queries > 192. issue( 'BINDING_LIMIT' ). RETURN. ENDIF.
    ctx-instance->get_single_ref( EXPORTING p_full_name = local_full_name( current ) p_grade = cl_abap_compiler=>grade_properties
      IMPORTING p_result = occurrences p_error = error p_abort = abort EXCEPTIONS OTHERS = 1 ).
    IF sy-subrc <> 0 OR error = abap_true OR abort = abap_true. issue( 'BINDING_UNAVAILABLE' ). RETURN. ENDIF.
    LOOP AT occurrences INTO DATA(ref) WHERE tag = 'ME' AND grade <> cl_abap_compiler=>grade_definition.
      CHECK ref-statement IS BOUND AND ref-statement->source_info IS BOUND.
      physical = ref-statement->source_info->name.
      kind = COND #( WHEN physical = ctx-master THEN 'PROG' ELSE 'INCL' ).
      DATA(doc) = load_source( physical = physical kind = kind ).
      IF doc IS NOT BOUND. CONTINUE. ENDIF.
      IF doc->issue IS NOT INITIAL. issue( doc->issue ). CONTINUE. ENDIF.
      DATA(relation) = zcl_ai_references=>classify_site( ref = ref source = doc->source
        target = VALUE #( object_type = 'METH' ) ).
      IF relation = 'DECLARATION_ONLY'. CONTINUE. ENDIF.
      IF relation IS INITIAL. issue( 'UNVERIFIED_SOURCE_POSITION' ). CONTINUE. ENDIF.
      DATA(args) = doc->info-source_target.
      args-start_line = ref-statement->start_line. args-end_line = ref-statement->end_line.
      DATA(site) = VALUE zcl_ai_references=>ty_hit( relation = relation binding = 'CLASS_DECLARATION'
        caller_type = doc->info-object_type caller_name = physical package_name = doc->info-package_name
        start_line = args-start_line end_line = args-end_line operand_line = ref-line operand_column = ref-column + 1
        read_source_args = args ).
      DATA(owner) = owner_at( doc = doc->* hit = site main = ctx-master ).
      IF owner IS INITIAL.
        issue( 'CALLER_SCOPE_UNRESOLVED' ).
        owner = VALUE #( id = |UNRESOLVED_CALLER:{ physical }| object_type = 'UNRESOLVED_CALLER'
          object_name = physical physical_include = physical package_name = doc->info-package_name
          state = 'CALLER_SCOPE_UNRESOLVED' ).
      ENDIF.
      add_site( other = owner hit = site ).
      IF halted = abap_true. RETURN. ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD outgoing.
    DATA(kind) = COND string( WHEN current-physical_include = current-main_program THEN 'PROG' ELSE 'INCL' ).
    DATA(doc) = load_source( physical = CONV #( current-physical_include ) kind = kind ).
    CHECK doc IS BOUND.
    IF doc->issue IS NOT INITIAL. issue( doc->issue ). RETURN. ENDIF.
    READ TABLE doc->scopes INTO DATA(block) WITH KEY kind = current-object_type name = current-object_name.
    IF sy-subrc <> 0 AND current-object_type = 'LOCAL_METH'.
      DATA: owner TYPE string, member TYPE string.
      SPLIT current-object_name AT '=>' INTO owner member.
      READ TABLE doc->scopes INTO block WITH KEY kind = 'UNKNOWN' name = member first = current-source_target-start_line.
    ENDIF.
    IF sy-subrc <> 0. issue( 'CALLER_SCOPE_UNRESOLVED' ). RETURN. ENDIF.
    classic_calls( doc = doc->* block = block ).
    IF halted IS INITIAL. method_calls( doc = doc->* block = block ). ENDIF.
  ENDMETHOD.

  METHOD classic_calls.
    DATA macro TYPE abap_bool.
    LOOP AT doc-statements INTO DATA(st).
      CHECK st-from > 0 AND st-to >= st-from.
      DATA(first) = doc-tokens[ st-from ].
      IF first-str = 'DEFINE'.
        macro = abap_true. IF doc-tokens[ st-to ]-str = 'END-OF-DEFINITION'. CLEAR macro. ENDIF. CONTINUE.
      ENDIF.
      IF first-str = 'END-OF-DEFINITION'. CLEAR macro. CONTINUE. ENDIF.
      CHECK macro IS INITIAL AND first-row >= block-first AND first-row <= block-last.
      IF first-row = block-first AND first-col < block-col_from OR first-row = block-last AND first-col > block-col_to. CONTINUE. ENDIF.
      IF unit_master IS NOT INITIAL AND is_skipped( row = first-row col = CONV i( first-col ) ) = abap_true. CONTINUE. ENDIF.
      IF unit_master IS NOT INITIAL AND first-type <> 'S' AND ( first-str CS '->(' OR first-str CS '=>(' ).
        issue( 'DYNAMIC_METHOD' ).
      ENDIF.
      DATA(idx) = st-from + 1. CHECK idx <= st-to.
      DATA: kind TYPE string, name TYPE string, relation TYPE string.
      CLEAR: kind, name, relation.
      CASE first-str.
        WHEN 'PERFORM'.
          IF unit_master IS INITIAL OR doc-tokens[ idx ]-str CP '(*'.
            issue( 'PERFORM_NOT_EXPANDED' ).
          ELSE.
            LOOP AT doc-tokens INTO DATA(word) FROM idx TO st-to WHERE str = 'PROGRAM'.
              issue( 'EXTERNAL_PERFORM' ). EXIT.
            ENDLOOP.
          ENDIF.
          CONTINUE.
        WHEN 'INCLUDE'.
          IF unit_master IS INITIAL AND doc-tokens[ idx ]-str <> 'TYPE' AND doc-tokens[ idx ]-str <> 'STRUCTURE'.
            issue( 'INCLUDED_SOURCE_NOT_EXPANDED' ).
          ENDIF.
          CONTINUE.
        WHEN 'CALL'.
          IF doc-tokens[ idx ]-str = 'METHOD'.
            IF idx < st-to.
              DATA(operand_text) = doc-tokens[ idx + 1 ]-str.
              IF operand_text CS '->(' OR operand_text CS '=>(' OR operand_text CP '(*'. issue( 'DYNAMIC_METHOD' ). ENDIF.
            ENDIF.
            CONTINUE.
          ENDIF.
          CHECK doc-tokens[ idx ]-str = 'FUNCTION'. ADD 1 TO idx. CHECK idx <= st-to.
          DATA(func) = doc-tokens[ idx ]-str.
          FIND REGEX '^''([A-Z0-9_/]+)''$' IN func IGNORING CASE SUBMATCHES name.
          IF sy-subrc <> 0. issue( 'DYNAMIC_FUNCTION' ). CONTINUE. ENDIF.
          DATA(tail) = idx + 1. DATA(remote) = abap_false.
          LOOP AT doc-tokens INTO DATA(t) FROM tail TO st-to.
            CASE t-str.
              WHEN 'EXPORTING' OR 'IMPORTING' OR 'CHANGING' OR 'TABLES' OR 'EXCEPTIONS' OR 'PARAMETER-TABLE'. EXIT.
              WHEN 'DESTINATION'. remote = abap_true. EXIT.
            ENDCASE.
          ENDLOOP.
          IF remote = abap_true. issue( 'RFC_DESTINATION' ). CONTINUE. ENDIF.
          kind = 'FUNC'. relation = 'CALL_FUNCTION'.
        WHEN 'SUBMIT'.
          name = doc-tokens[ idx ]-str.
          IF name CP '(*'. issue( 'DYNAMIC_SUBMIT' ). CONTINUE. ENDIF.
          kind = 'PROG'. relation = 'SUBMIT'.
        WHEN OTHERS. CONTINUE.
      ENDCASE.
      DATA(info) = identify( kind = kind name = to_upper( name ) ).
      IF info IS INITIAL. issue( 'TARGET_UNRESOLVED' ). CONTINUE. ENDIF.
      DATA(operand) = doc-tokens[ idx ].
      DATA(args) = doc-info-source_target. args-start_line = first-row. args-end_line = st-trow.
      add_site( other = node_for( info ) hit = VALUE #( relation = relation caller_type = doc-info-object_type
        caller_name = doc-physical package_name = doc-info-package_name start_line = first-row end_line = st-trow
        operand_line = operand-row operand_column = operand-col + 1 read_source_args = args ) ).
      IF halted = abap_true. EXIT. ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD compiler_for.
    DATA: master TYPE progname, masters TYPE STANDARD TABLE OF progname WITH EMPTY KEY, inactive TYPE progname.
    DATA(context_main) = unit_master.
    IF context_main IS INITIAL. context_main = current-main_program. ENDIF.
    IF context_main IS NOT INITIAL.
      master = context_main.
      IF doc-physical <> master.
        IF doc-info-owner_type = 'CLAS' AND cl_oo_classname_service=>get_classpool_name( CONV #( doc-info-owner_name ) ) = master.
          " 活动类元数据已经把此物理 Include 归到本类。
        ELSE.
          SELECT SINGLE master INTO inactive FROM d010inc WHERE master = context_main AND include = doc-physical.
          IF sy-subrc <> 0. context-issue = 'SOURCE_OUTSIDE_COMPILER_CONTEXT'. RETURN. ENDIF.
          CLEAR inactive.
        ENDIF.
      ENDIF.
    ELSEIF doc-info-owner_type = 'CLAS'.
      master = cl_oo_classname_service=>get_classpool_name( CONV #( doc-info-owner_name ) ).
    ELSE.
      SELECT DISTINCT master INTO TABLE masters UP TO 2 ROWS FROM d010inc WHERE include = doc-physical ORDER BY master.
      IF lines( masters ) <> 1. context-issue = 'NO_UNIQUE_COMPILER_CONTEXT'. RETURN. ENDIF.
      master = masters[ 1 ].
    ENDIF.
    READ TABLE compilers ASSIGNING FIELD-SYMBOL(<ctx>) WITH TABLE KEY master = master.
    IF sy-subrc <> 0.
      IF lines( compilers ) >= 12. context-issue = 'COMPILER_CONTEXT_LIMIT'. RETURN. ENDIF.
      INSERT VALUE #( master = master ) INTO TABLE compilers ASSIGNING <ctx>.
      IF zcl_ai_repository=>may_read_program( master ) = abap_false. <ctx>-issue = 'COMPILER_CONTEXT_UNAVAILABLE'.
      ELSE.
        SELECT SINGLE progname INTO inactive FROM reposrc WHERE progname = master AND r3state = 'I'.
        IF sy-subrc <> 0.
          SELECT SINGLE r~progname INTO inactive FROM d010inc AS i INNER JOIN reposrc AS r
            ON r~progname = i~include WHERE i~master = master AND r~r3state = 'I'.
        ENDIF.
        IF inactive IS NOT INITIAL. <ctx>-issue = 'INACTIVE_COMPILER_CONTEXT'.
        ELSE.
          CREATE OBJECT <ctx>-instance EXPORTING p_name = master EXCEPTIONS OTHERS = 1.
          IF sy-subrc <> 0. <ctx>-issue = 'COMPILER_UNAVAILABLE'. ENDIF.
        ENDIF.
      ENDIF.
    ENDIF.
    context = <ctx>.
  ENDMETHOD.

  METHOD method_calls.
    DATA: names TYPE scr_names_tags_grades, occurrences TYPE scr_refs, error TYPE abap_bool, abort TYPE abap_bool.
    DATA(ctx) = compiler_for( doc ).
    IF unit_master IS NOT INITIAL. unit_compiler = ctx. unit_compiler_ready = abap_true. ENDIF.
    IF ctx-issue IS NOT INITIAL. issue( ctx-issue ). RETURN. ENDIF.
    DATA(compiler) = ctx-instance.
    compiler->get_full_names_for_range( EXPORTING p_include = doc-physical
      p_line_from = block-first p_column_from = block-col_from p_line_to = block-last p_column_to = block-col_to
      IMPORTING p_names_tags_grades = names p_error = error p_abort = abort EXCEPTIONS OTHERS = 1 ).
    IF sy-subrc <> 0 OR abort = abap_true OR error = abap_true. issue( 'COMPILER_RANGE_UNAVAILABLE' ). RETURN. ENDIF.
    DATA seen TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.
    LOOP AT names INTO DATA(entry).
      CHECK entry-tag = 'ME' OR unit_master IS NOT INITIAL AND entry-tag = 'TY'.
      INSERT entry-full_name INTO TABLE seen. CHECK sy-subrc = 0.
      DATA(type_target) = VALUE zcl_ai_repository=>ty_object_info( ).
      DATA(grade) = cl_abap_compiler=>grade_properties.
      IF entry-tag = 'TY'.
        DATA(oo_name) = CONV string( '' ).
        FIND REGEX '^\\TY:([A-Z0-9_/]+)$' IN entry-full_name SUBMATCHES oo_name.
        CHECK sy-subrc = 0 AND strlen( oo_name ) <= 30.
        " 先区别全局类/接口和字典类型。只发布通过现有对象权限检查的身份。
        DATA oo_kind TYPE tadir-object.
        SELECT SINGLE object INTO oo_kind FROM tadir WHERE pgmid = 'R3TR' AND obj_name = oo_name
          AND object IN ('CLAS','INTF') AND delflag = space.
        CHECK sy-subrc = 0.
        type_target = identify( kind = CONV #( oo_kind ) name = oo_name ).
        IF type_target IS INITIAL. issue( 'TYPE_TARGET_UNAVAILABLE' ). CONTINUE. ENDIF.
        grade = cl_abap_compiler=>grade_direct.
      ENDIF.
      ADD 1 TO binding_queries.
      IF binding_queries > 192. issue( 'BINDING_LIMIT' ). RETURN. ENDIF.
      CLEAR: occurrences, error, abort.
      compiler->get_single_ref( EXPORTING p_full_name = entry-full_name p_grade = grade
        IMPORTING p_result = occurrences p_error = error p_abort = abort EXCEPTIONS OTHERS = 1 ).
      IF sy-subrc <> 0 OR error = abap_true OR abort = abap_true. issue( 'BINDING_UNAVAILABLE' ). CONTINUE. ENDIF.
      LOOP AT occurrences INTO DATA(ref).
        CHECK ref-tag = entry-tag AND ref-grade <> cl_abap_compiler=>grade_definition AND ref-statement IS BOUND.
        CHECK ref-statement->source_info IS BOUND AND ref-statement->source_info->name = doc-physical.
        CHECK ref-line >= block-first AND ref-line <= block-last.
        IF ref-line = block-first AND ref-column < block-col_from OR ref-line = block-last AND ref-column > block-col_to. CONTINUE. ENDIF.
        IF unit_master IS NOT INITIAL AND is_skipped( row = ref-line col = ref-column ) = abap_true. CONTINUE. ENDIF.
        IF entry-tag = 'TY'. collect_type( doc = doc ref = ref target = type_target ). CONTINUE. ENDIF.
        DATA(relation) = zcl_ai_references=>classify_site( ref = ref source = doc-source target = VALUE #( object_type = 'METH' ) ).
        IF relation = 'DECLARATION_ONLY'. CONTINUE. ENDIF.
        IF relation IS INITIAL. issue( 'UNVERIFIED_SOURCE_POSITION' ). CONTINUE. ENDIF.
        DATA: full TYPE string, next TYPE string, owner TYPE string, member TYPE string, iface TYPE string.
        CLEAR: full, owner, member, iface.
        compiler->get_full_name_for_position( EXPORTING p_include = doc-physical p_line = ref-line p_column = ref-column
          IMPORTING p_full_name = full p_error = error p_abort = abort EXCEPTIONS OTHERS = 1 ).
        IF sy-subrc <> 0 OR error = abap_true OR abort = abap_true OR full IS INITIAL. issue( 'BINDING_UNAVAILABLE' ). CONTINUE. ENDIF.
        DO 8 TIMES.
          CLEAR next. compiler->get_alias_full_name( EXPORTING p_full_name = full IMPORTING p_alias_full_name = next EXCEPTIONS OTHERS = 1 ).
          IF sy-subrc <> 0 OR next IS INITIAL OR next = full. EXIT. ENDIF.
          full = next.
        ENDDO.
        DATA(other) = VALUE ty_node( ).
        DATA(binding) = CONV string( 'CLASS_DECLARATION' ).
        IF full CP '\PR:*'.
          " 依赖、SQL 等共用的单元扫描保持原有输出，只扩展调用图。
          IF unit_doc IS BOUND. CONTINUE. ENDIF.
          other = local_target( ctx = ctx full = full ).
          IF other IS INITIAL. issue( 'LOCAL_OR_UNRESOLVED_METHOD_TARGET' ). CONTINUE. ENDIF.
        ELSE.
          FIND REGEX '^\\TY:([^\\]+)\\IN:([^\\]+)\\ME:([^\\]+)$' IN full SUBMATCHES owner iface member.
          IF sy-subrc = 0. member = iface && '~' && member.
          ELSE.
            FIND REGEX '^\\TY:([^\\]+)\\ME:([^\\]+)$' IN full SUBMATCHES owner member.
            IF sy-subrc <> 0. issue( 'LOCAL_OR_UNRESOLVED_METHOD_TARGET' ). CONTINUE. ENDIF.
          ENDIF.
          DATA(target) = identify( kind = 'METH' name = owner && '=>' && member ).
          IF target IS INITIAL. issue( 'METHOD_TARGET_UNAVAILABLE' ). CONTINUE. ENDIF.
          IF target-owner_type = 'INTF'. binding = 'INTERFACE_DECLARATION'. ENDIF.
          other = node_for( target ).
        ENDIF.
        DATA(args) = doc-info-source_target. args-start_line = ref-statement->start_line. args-end_line = ref-statement->end_line.
        add_site( other = other hit = VALUE #( relation = relation binding = binding caller_type = doc-info-object_type
          caller_name = doc-physical package_name = doc-info-package_name start_line = args-start_line end_line = args-end_line
          operand_line = ref-line operand_column = ref-column + 1 read_source_args = args ) ).
        IF halted = abap_true. RETURN. ENDIF.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD collect_type.
    DATA(relation) = zcl_ai_references=>classify_site( ref = ref source = doc-source target = target ).
    IF relation IS INITIAL OR relation = 'DECLARATION_ONLY'. RETURN. ENDIF.
    DATA(full) = bound_type( physical = doc-physical row = ref-line col = ref-column + 1 ).
    IF full <> '\TY:' && target-object_name.
      issue( 'TYPE_BINDING_UNAVAILABLE' ). RETURN.
    ENDIF.
    " 全局类声明段是分离的物理 Include，不一定包含外围 CLASS ... DEFINITION 起始语句。
    IF doc-info-owner_type = 'CLAS' AND relation = 'INTERFACE_INCLUSION'.
      relation = 'INTERFACE_IMPLEMENTATION'.
    ENDIF.
    DATA(args) = doc-info-source_target.
    args-start_line = ref-statement->start_line. args-end_line = ref-statement->end_line.
    add_site( other = node_for( target ) hit = VALUE #( relation = relation binding = 'STATIC_TYPE'
      caller_type = doc-info-object_type caller_name = doc-physical package_name = doc-info-package_name
      start_line = args-start_line end_line = args-end_line operand_line = ref-line operand_column = ref-column + 1
      read_source_args = args ) ).
  ENDMETHOD.

  METHOD add_site.
    IF unit_doc IS BOUND.
      IF line_exists( unit_sites[ target-object_type = other-object_type target-object_name = other-object_name
                                  hit-relation = hit-relation hit-operand_line = hit-operand_line hit-operand_column = hit-operand_column ] ).
        RETURN.
      ENDIF.
      IF unit_site_count >= 10000. halted = abap_true. issue( 'SITE_BUDGET' ). RETURN. ENDIF.
      DATA(unit_site) = VALUE ty_unit_site( target = identify( kind = other-object_type name = other-object_name ) hit = hit
                          scope_type = unit_doc->info-object_type scope_name = unit_doc->physical ).
      LOOP AT unit_doc->scopes INTO DATA(block) WHERE first <= hit-operand_line AND last >= hit-operand_line.
        IF hit-operand_line = block-first AND hit-operand_column <= block-col_from. CONTINUE. ENDIF.
        IF hit-operand_line = block-last AND hit-operand_column > block-col_to. CONTINUE. ENDIF.
        unit_site-scope_type = block-kind. unit_site-scope_name = block-name. EXIT.
      ENDLOOP.
      APPEND unit_site TO unit_sites. ADD 1 TO unit_site_count. RETURN.
    ENDIF.
    DATA(caller) = current-id. DATA(callee) = other-id.
    IF options-direction = 'INCOMING'. caller = other-id. callee = current-id. ENDIF.
    READ TABLE graph-edges ASSIGNING FIELD-SYMBOL(<edge>) WITH KEY caller_id = caller callee_id = callee relation = hit-relation.
    IF sy-subrc = 0.
      IF line_exists( <edge>-sites[ caller_name = hit-caller_name operand_line = hit-operand_line operand_column = hit-operand_column ] ). RETURN. ENDIF.
    ENDIF.
    IF graph-coverage-verified_sites >= options-max_results.
      issue( 'RESULT_LIMIT' ). graph-coverage-stop_reason = 'RESULT_LIMIT'. halted = abap_true. RETURN.
    ENDIF.
    IF NOT line_exists( graph-nodes[ id = other-id ] ).
      DATA(n) = other. n-level = current-level + 1. APPEND n TO graph-nodes.
    ENDIF.
    IF <edge> IS NOT ASSIGNED.
      DATA(cycle) = closes_cycle( caller = caller callee = callee ).
      APPEND VALUE #( caller_id = caller callee_id = callee relation = hit-relation cycle = cycle ) TO graph-edges ASSIGNING <edge>.
    ENDIF.
    APPEND hit TO <edge>-sites. ADD 1 TO graph-coverage-verified_sites.
  ENDMETHOD.

  METHOD closes_cycle.
    " 已存在 callee 到 caller 的有向路径时，新增边才构成环；共享后继本身不构成环。
    DATA pending TYPE string_table. APPEND callee TO pending. DATA idx TYPE i.
    WHILE idx < lines( pending ).
      ADD 1 TO idx. DATA(id) = pending[ idx ].
      IF id = caller. yes = abap_true. RETURN. ENDIF.
      LOOP AT graph-edges INTO DATA(edge) WHERE caller_id = id.
        IF NOT line_exists( pending[ table_line = edge-callee_id ] ). APPEND edge-callee_id TO pending. ENDIF.
      ENDLOOP.
    ENDWHILE.
  ENDMETHOD.
ENDCLASS.

