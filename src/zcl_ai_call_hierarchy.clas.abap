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
           BEGIN OF ty_parameter,
             section TYPE string, formal TYPE string, actual TYPE string, line TYPE i,
           END OF ty_parameter,
           ty_parameters TYPE STANDARD TABLE OF ty_parameter WITH EMPTY KEY,
           BEGIN OF ty_context,
             caller_id TYPE string, callee_id TYPE string, physical_include TYPE string, main_program TYPE string,
             operand_line TYPE i, operand_column TYPE i, start_line TYPE i, end_line TYPE i, source_sha256 TYPE string,
             status TYPE string, statement TYPE string, guards TYPE string_table, guards_partial TYPE abap_bool,
             guard_outcomes TYPE string_table, entry_conditions TYPE string_table,
             definition_include TYPE string, definition_line TYPE i, definition_sha256 TYPE string,
             parameters_status TYPE string, parameters TYPE ty_parameters,
           END OF ty_context,
           ty_contexts TYPE STANDARD TABLE OF ty_context WITH EMPTY KEY,
           BEGIN OF ty_dynamic_site,
             reason TYPE string, operand TYPE string, boundary TYPE string, site TYPE ty_context,
             read_source_args TYPE zcl_ai_repository=>ty_source_target,
             candidate_status TYPE string, candidate TYPE zcl_ai_repository=>ty_source_target,
           END OF ty_dynamic_site,
           ty_dynamic_sites TYPE STANDARD TABLE OF ty_dynamic_site WITH EMPTY KEY,
           BEGIN OF ty_result,
             status TYPE string, message TYPE string, direction TYPE string, root_id TYPE string,
             nodes TYPE ty_nodes, edges TYPE ty_edges, coverage TYPE ty_coverage, contexts TYPE ty_contexts,
             dynamic_sites TYPE ty_dynamic_sites, dynamic_truncated TYPE abap_bool,
           END OF ty_result.
    " 物理行、列从 1 开始，指向 PERFORM 词首。返回的 operand 坐标仍指向例程名。
    METHODS resolve_perform IMPORTING physical TYPE progname package_name TYPE string source_sha256 TYPE string
                                     call_line TYPE i call_col TYPE i RETURNING VALUE(item) TYPE ty_context.
    METHODS get_call_hierarchy IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    TYPES: BEGIN OF ty_scope,
             first TYPE i, last TYPE i, col_from TYPE i, col_to TYPE i, kind TYPE string, name TYPE string,
              name_row TYPE i, name_col TYPE i, stmt_index TYPE i,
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
    TYPES: BEGIN OF ty_window,
             page TYPE zcl_ai_repository=>ty_read_result, doc TYPE ty_unit,
             package_name TYPE string, master TYPE progname, first TYPE i, last TYPE i,
           END OF ty_window.
    CLASS-METHODS procedure_window IMPORTING kind TYPE string name TYPE string package_name TYPE string OPTIONAL
      RETURNING VALUE(window) TYPE ty_window.
    " 一个实例服务于一次根对象分析，跨物理源码共用活动编译器和预算。
    METHODS scan_unit IMPORTING physical TYPE progname kind TYPE string master TYPE progname package_name TYPE string OPTIONAL
                                lexical_only TYPE abap_bool DEFAULT abap_false
                      RETURNING VALUE(result) TYPE ty_unit.
    METHODS bound_type IMPORTING physical TYPE progname row TYPE i col TYPE i RETURNING VALUE(full_name) TYPE string.
  PRIVATE SECTION.
    TYPES: BEGIN OF ty_position,
             row TYPE i, col TYPE i, stmt TYPE i, chained TYPE abap_bool,
           END OF ty_position,
           ty_positions TYPE HASHED TABLE OF ty_position WITH UNIQUE KEY row col,
           BEGIN OF ty_source,
             physical TYPE progname, info TYPE zcl_ai_repository=>ty_object_info, source TYPE seop_source_string,
             scopes TYPE ty_scopes, tokens TYPE ty_tokens, statements TYPE ty_statements, issue TYPE string, digest TYPE string, calls TYPE ty_positions,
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
    DATA prepared TYPE HASHED TABLE OF ty_compiler WITH UNIQUE KEY master.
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
    METHODS procedure_root RETURNING VALUE(node) TYPE ty_node.
    METHODS exact_unit_sites IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    METHODS form_target IMPORTING ctx TYPE ty_compiler name TYPE string RETURNING VALUE(node) TYPE ty_node.
    METHODS local_root RETURNING VALUE(node) TYPE ty_node.
    METHODS incoming_form.
    METHODS task_boundary IMPORTING doc TYPE ty_source st TYPE sstmnt RETURNING VALUE(reason) TYPE string.
    METHODS perform_issue IMPORTING doc TYPE ty_source st TYPE sstmnt RETURNING VALUE(reason) TYPE string.
    METHODS incoming.
    METHODS incoming_local.
    METHODS outgoing.
    METHODS compiler_for IMPORTING doc TYPE ty_source RETURNING VALUE(context) TYPE ty_compiler.
    METHODS method_calls IMPORTING doc TYPE ty_source block TYPE ty_scope.
    METHODS dynamic_site IMPORTING doc TYPE ty_source st TYPE sstmnt pos TYPE i reason TYPE string.
    METHODS literal_method IMPORTING operand TYPE string RETURNING VALUE(candidate) TYPE zcl_ai_repository=>ty_source_target.
    METHODS classic_calls IMPORTING doc TYPE ty_source block TYPE ty_scope.
    METHODS source_digest IMPORTING doc TYPE REF TO ty_source RETURNING VALUE(value) TYPE string.
    METHODS source_slice IMPORTING doc TYPE ty_source st TYPE sstmnt RETURNING VALUE(text) TYPE string.
    METHODS specialize_entry IMPORTING def TYPE ty_source decl TYPE ty_scope CHANGING item TYPE ty_context.
    METHODS read_form_args IMPORTING doc TYPE ty_source st TYPE sstmnt callee TYPE string CHANGING item TYPE ty_context.
    METHODS context_for IMPORTING caller TYPE string callee TYPE string hit TYPE zcl_ai_references=>ty_hit
      RETURNING VALUE(item) TYPE ty_context.
    METHODS add_site IMPORTING other TYPE ty_node hit TYPE zcl_ai_references=>ty_hit.
    METHODS closes_cycle IMPORTING caller TYPE string callee TYPE string RETURNING VALUE(yes) TYPE abap_bool.
    METHODS issue IMPORTING reason TYPE string amount TYPE i DEFAULT 1.
ENDCLASS.

CLASS zcl_ai_call_hierarchy IMPLEMENTATION.
  METHOD resolve_perform.
    " 每次独立解析，避免与同一实例的其他扫描共用活动版本、宿主或权限缓存。
    item-status = 'PERFORM_UNVERIFIED'.
    CHECK physical IS NOT INITIAL AND call_line > 0 AND call_col > 0 AND strlen( source_sha256 ) = 64.
    DATA(reader) = NEW zcl_ai_call_hierarchy( ).
    reader->repo = NEW #( ).
    reader->options-package_name = to_upper( condense( package_name ) ).
    CHECK strlen( reader->options-package_name ) <= 30 AND reader->options-package_name NA '*+?% '.
    DATA subc TYPE trdir-subc.
    SELECT SINGLE subc INTO subc FROM trdir WHERE name = physical.
    CHECK sy-subrc = 0.
    DATA(kind) = COND string( WHEN subc = 'I' THEN 'INCL' ELSE 'PROG' ).
    DATA(doc) = reader->load_source( physical = physical kind = kind ).
    CHECK doc IS BOUND AND doc->issue IS INITIAL AND doc->info-source_status = 'READABLE'.
    CHECK reader->source_digest( doc ) = to_lower( source_sha256 ).

    " 只能有一条以指定行列起始的静态、立即、非链式调用。
    DATA matched TYPE sstmnt.
    LOOP AT doc->statements INTO DATA(st) WHERE from > 0 AND trow >= call_line.
      DATA(head) = doc->tokens[ st-from ].
      IF head-row > call_line. EXIT. ENDIF.
      CHECK head-row = call_line AND head-col + 1 = call_col AND head-str = 'PERFORM'.
      IF matched IS NOT INITIAL OR reader->perform_issue( doc = doc->* st = st ) IS NOT INITIAL. RETURN. ENDIF.
      matched = st.
    ENDLOOP.
    CHECK matched IS NOT INITIAL.
    DATA(operand) = doc->tokens[ matched-from + 1 ].
    DATA(main) = physical.
    IF kind = 'INCL'.
      DATA hosts TYPE STANDARD TABLE OF progname WITH EMPTY KEY.
      SELECT DISTINCT master INTO TABLE hosts UP TO 2 ROWS FROM d010inc WHERE include = physical ORDER BY master.
      CHECK lines( hosts ) = 1.
      main = hosts[ 1 ].
      DATA(host) = reader->identify( kind = 'PROG' name = CONV #( main ) ).
      CHECK host-source_status = 'READABLE' AND ( reader->options-package_name IS INITIAL OR
            host-package_name = reader->options-package_name ).
    ENDIF.
    reader->unit_master = main. reader->unit_doc = doc.
    reader->unit_skipped = reader->test_ranges( doc->* ).
    DATA(macros) = reader->macro_ranges( doc->* ).
    APPEND LINES OF macros TO reader->unit_skipped.
    CHECK reader->is_skipped( row = call_line col = call_col - 1 ) = abap_false.
    DATA(ctx) = reader->compiler_for( doc->* ).
    CHECK ctx-issue IS INITIAL AND ctx-instance IS BOUND AND ctx-master = main.
    DATA(target) = reader->form_target( ctx = ctx name = CONV #( operand-str ) ).
    CHECK target-object_type = 'FORM' AND target-main_program = main AND target-source_status = 'READABLE'.

    " 相同例程的各次调用必须分别取实参。复杂形参、缺失签名或定义不可核实时不返回绑定。
    DATA(site) = VALUE zcl_ai_references=>ty_hit( relation = 'PERFORM' binding = 'LOCAL_FORM'
      caller_type = kind caller_name = physical package_name = doc->info-package_name
      start_line = call_line end_line = matched-trow operand_line = operand-row operand_column = operand-col + 1 ).
    DATA(caller) = reader->owner_at( doc = doc->* hit = site main = main ).
    CHECK caller-id IS NOT INITIAL.
    caller-main_program = main.
    APPEND caller TO reader->graph-nodes.
    IF target-id <> caller-id. APPEND target TO reader->graph-nodes. ENDIF.
    DATA(point) = reader->context_for( caller = caller-id callee = target-id hit = site ).
    CHECK point-status = 'STATIC_SITE' AND point-parameters_status = 'POSITIONAL'
      AND point-source_sha256 = doc->digest AND point-definition_include = target-physical_include
      AND point-definition_line = target-source_target-start_line AND point-definition_line > 0
      AND strlen( point-definition_sha256 ) = 64.
    item = point.
  ENDMETHOD.

  METHOD get_call_hierarchy.
    CLEAR: graph, identities, sources, compilers, prepared, local_bindings, halted, current, binding_queries, source_lines,
           unit_master, unit_doc, unit_sites, unit_tests, unit_skipped, unit_site_count, unit_type_checks, unit_compiler, unit_compiler_ready,
           role_by_class, role_queue, role_next.
    DATA(requested) = to_upper( condense( input-object_type ) ).
    IF requested = 'UNIT_FUNC' OR requested = 'UNIT_METH' OR ( requested = 'FORM' AND input-object_name CS '=>' ).
      result = exact_unit_sites( input ). RETURN.
    ENDIF.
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
        OR ( input-object_name IS INITIAL AND ( ( options-object_type <> 'LOCAL_METH' AND options-object_type <> 'FORM' AND options-object_type <> 'MODULE' ) OR options-source_line <= 0 ) )
        OR options-source_line < 0.
      graph-message = 'Choose INCOMING or OUTGOING, an exact object and caller package, depth 1..2 and max_results 1..100.'.
      result = graph. RETURN.
    ENDIF.
    IF options-object_type <> 'METH' AND options-object_type <> 'FUNC'
        AND options-object_type <> 'LOCAL_METH' AND options-object_type <> 'FORM' AND options-object_type <> 'MODULE'
       AND NOT ( options-object_type = 'PROG' AND options-direction = 'INCOMING' ).
      graph-status = 'UNSUPPORTED'. graph-message = 'Use METH, LOCAL_METH, FORM, MODULE, FUNC, or INCOMING for an executable PROG.'.
      result = graph. RETURN.
    ENDIF.
    DATA node TYPE ty_node.
    IF options-object_type = 'FORM' OR options-object_type = 'MODULE' OR options-object_type = 'LOCAL_METH'.
      IF options-object_type = 'LOCAL_METH'. node = local_root( ).
      ELSE. node = procedure_root( ). ENDIF.
      IF node IS INITIAL. result = graph. RETURN. ENDIF.
      graph-status = 'OK'.
      graph-coverage-evidence_basis = 'VISIBLE_ACTIVE_COMPILER_AND_SOURCE'.
      IF options-object_type = 'MODULE' AND options-direction = 'INCOMING'.
        graph-status = 'UNSUPPORTED'. graph-message = 'Use QUERY_ADT SCREEN_DETAILS for Dynpro flow. MODULE supports OUTGOING only.'.
        result = graph. RETURN.
      ENDIF.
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
            AND NOT ( ( current-object_type = 'LOCAL_METH' OR current-object_type = 'FORM' OR
                        current-object_type = 'MODULE' AND options-direction = 'OUTGOING' ) AND current-main_program IS NOT INITIAL ).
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
    CLEAR prepared.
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
    " 实现可在另一个 Include。优先核对编译器定位的活动声明，再沿实际 INCLUDE 边寻找。
    IF unit_doc IS BOUND AND unit_master IS NOT INITIAL AND unit_master <> unit_doc->physical
      AND binding_queries < 192 AND role_queue IS INITIAL.
      DATA(ctx) = compiler_for( unit_doc->* ).
      IF ctx-issue IS INITIAL AND ctx-instance IS BOUND AND ctx-master = unit_master.
        DATA: refs_for_type TYPE scr_refs, failed TYPE abap_bool, aborted TYPE abap_bool.
        DATA(fqn) = '\PR:' && unit_master && '\TY:' && name.
        ADD 1 TO binding_queries.
        ctx-instance->get_single_ref( EXPORTING p_full_name = fqn p_grade = cl_abap_compiler=>grade_definition
          IMPORTING p_result = refs_for_type p_error = failed p_abort = aborted EXCEPTIONS OTHERS = 1 ).
        IF sy-subrc = 0 AND failed IS INITIAL AND aborted IS INITIAL.
          LOOP AT refs_for_type INTO DATA(hit) WHERE tag = 'TY' AND grade = cl_abap_compiler=>grade_definition.
            CHECK hit-statement IS BOUND AND hit-statement->source_info IS BOUND.
            DATA(inc) = CONV progname( hit-statement->source_info->name ).
            CHECK inc IS NOT INITIAL AND inc <> unit_doc->physical.
            IF inc <> unit_master.
              DATA verified TYPE progname.
              SELECT SINGLE include INTO verified FROM d010inc WHERE master = unit_master AND include = inc.
              CHECK sy-subrc = 0.
            ENDIF.
            DATA(decl) = load_source( physical = inc kind = COND #( WHEN inc = unit_master THEN 'PROG' ELSE 'INCL' ) ).
            CHECK decl IS BOUND AND decl->issue IS INITIAL.
            remember_classes( decl->* ).
            READ TABLE role_by_class INTO found WITH TABLE KEY name = name.
            IF sy-subrc = 0. role = found-role. RETURN. ENDIF.
          ENDLOOP.
        ENDIF.
      ENDIF.
    ENDIF.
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
    IF unit_master IS INITIAL.
      " 同一物理源只建一次操作数索引。链式语句共用坐标时不能推断一组唯一实参。
      LOOP AT doc->statements INTO DATA(line) WHERE from > 0.
        DATA(row_idx) = sy-tabix.
        CHECK line-to > line-from.
        DATA(idx) = line-from + 1.
        CASE doc->tokens[ line-from ]-str.
          WHEN 'PERFORM' OR 'SUBMIT'.
          WHEN 'CALL'.
            CHECK doc->tokens[ idx ]-str = 'FUNCTION' AND idx < line-to.
            ADD 1 TO idx.
          WHEN OTHERS. CONTINUE.
        ENDCASE.
        DATA(key_token) = doc->tokens[ idx ].
        INSERT VALUE #( row = key_token-row col = key_token-col stmt = row_idx chained = boolc( line-terminator <> '.' ) )
          INTO TABLE doc->calls.
        IF sy-subrc <> 0.
          READ TABLE doc->calls ASSIGNING FIELD-SYMBOL(<dup>) WITH TABLE KEY row = key_token-row col = key_token-col.
          IF sy-subrc = 0. <dup>-chained = abap_true. ENDIF.
        ENDIF.
      ENDLOOP.
    ENDIF.
  ENDMETHOD.

  METHOD outline.
    DATA: cls TYPE string, block TYPE ty_scope, macro TYPE abap_bool.
    LOOP AT doc-statements INTO DATA(st).
      DATA(si) = sy-tabix.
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
        WHEN 'METHOD' OR 'FUNCTION' OR 'FORM' OR 'MODULE'.
          CHECK st-to > st-from.
          CLEAR block. block-first = first-row. block-col_from = first-col. block-stmt_index = si.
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
            WHEN 'MODULE'.
              IF last-str = 'INPUT' OR last-str = 'OUTPUT'.
                block-kind = 'MODULE'. block-name = block-name && ':' && last-str.
              ELSE. CLEAR block. ENDIF.
          ENDCASE.
        WHEN 'ENDMETHOD' OR 'ENDFUNCTION' OR 'ENDFORM' OR 'ENDMODULE'.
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
      ELSEIF block-kind = 'LOCAL_METH' OR block-kind = 'FORM' OR block-kind = 'MODULE'.
        node = local_node( doc = doc block = block main = main ).
      ELSEIF block-kind = 'UNKNOWN' AND main IS NOT INITIAL.
        node = local_caller( doc = doc block = block ).
      ENDIF.
      RETURN.
    ENDLOOP.
    IF main IS NOT INITIAL AND doc-physical = main.
      " 仅将无歧义的显式报表事件作为调用方。未确认的全局位置保留原程序级别。
      DATA ev TYPE ty_scope.
      LOOP AT doc-statements INTO DATA(st) WHERE from > 0.
        DATA(tok) = doc-tokens[ st-from ].
        IF tok-row > hit-operand_line OR ( tok-row = hit-operand_line AND tok-col >= hit-operand_column ). EXIT. ENDIF.
        CASE tok-str.
          WHEN 'START-OF-SELECTION' OR 'END-OF-SELECTION' OR 'INITIALIZATION' OR 'LOAD-OF-PROGRAM'
            OR 'TOP-OF-PAGE' OR 'END-OF-PAGE'.
            ev = VALUE #( kind = 'EVENT' name = tok-str first = tok-row last = tok-row col_from = tok-col ).
          WHEN 'AT' OR 'GET' OR 'CLASS' OR 'FORM' OR 'FUNCTION' OR 'MODULE' OR 'INCLUDE' OR 'DEFINE'.
            CLEAR ev.
        ENDCASE.
      ENDLOOP.
      IF ev IS NOT INITIAL.
        node = local_node( doc = doc block = ev main = main ).
        node-id = |EVENT:{ main }:{ ev-name }:{ ev-first }|. RETURN.
      ENDIF.
    ENDIF.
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
    IF main IS NOT INITIAL AND ( block-kind = 'FORM' OR block-kind = 'MODULE' ).
      node-id = |{ block-kind }:{ main }:{ doc-physical }:{ block-name }|.
    ELSEIF main IS NOT INITIAL AND block-kind = 'LOCAL_METH' AND current-level > 0
       AND options-direction = 'INCOMING' AND options-object_type = 'METH'.
      " 汇合到同一宿主、同一过程时沿用已有节点。不同宿主不能拼接成一条路径。
      READ TABLE graph-nodes INTO DATA(prior) WITH KEY object_type = block-kind object_name = block-name
        physical_include = doc-physical main_program = main.
      IF sy-subrc = 0.
        node-id = prior-id.
      ELSEIF current-id = |{ current-object_type }:{ main }:{ current-physical_include }:{ current-object_name }|
          OR line_exists( graph-nodes[ id = node-id ] ).
        node-id = |{ block-kind }:{ main }:{ doc-physical }:{ block-name }|.
      ENDIF.
    ENDIF.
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

  METHOD form_target.
    " 按宿主中的定义绑定例程。名称相同、宿主不同的 Include 不能互相代替。
    CHECK ctx-instance IS BOUND AND ctx-issue IS INITIAL AND name IS NOT INITIAL.
    DATA(full) = '\PR:' && ctx-master && '\FO:' && name.
    READ TABLE local_bindings INTO DATA(cached) WITH TABLE KEY full_name = full.
    IF sy-subrc = 0. node = cached-node. RETURN. ENDIF.
    ADD 1 TO binding_queries.
    IF binding_queries > 192. issue( 'BINDING_LIMIT' ). RETURN. ENDIF.
    DATA: definitions TYPE scr_refs, error TYPE abap_bool, abort TYPE abap_bool.
    ctx-instance->get_single_ref( EXPORTING p_full_name = full p_grade = cl_abap_compiler=>grade_definition
      IMPORTING p_result = definitions p_error = error p_abort = abort EXCEPTIONS OTHERS = 1 ).
    IF sy-subrc <> 0 OR error = abap_true OR abort = abap_true. issue( 'FORM_BINDING_UNAVAILABLE' ). RETURN. ENDIF.
    LOOP AT definitions INTO DATA(ref) WHERE tag = 'FO' AND grade = cl_abap_compiler=>grade_definition.
      CHECK ref-statement IS BOUND AND ref-statement->source_info IS BOUND.
      DATA(physical) = CONV progname( ref-statement->source_info->name ).
      CHECK physical = ref-statement->source_info->name.
      DATA(kind) = COND string( WHEN physical = ctx-master THEN 'PROG' ELSE 'INCL' ).
      DATA(part) = load_source( physical = physical kind = kind ).
      CHECK part IS BOUND.
      IF part->issue IS NOT INITIAL. issue( part->issue ). CONTINUE. ENDIF.
      READ TABLE part->scopes INTO DATA(block) WITH KEY kind = 'FORM' name = name name_row = ref-line name_col = ref-column.
      CHECK sy-subrc = 0.
      IF node IS NOT INITIAL AND ( node-physical_include <> physical OR node-source_target-start_line <> block-first ).
        CLEAR node. issue( 'FORM_DEFINITION_AMBIGUOUS' ). EXIT.
      ENDIF.
      node = local_node( doc = part->* block = block main = ctx-master ).
    ENDLOOP.
    INSERT VALUE #( full_name = full node = node ) INTO TABLE local_bindings.
  ENDMETHOD.

  METHOD procedure_window.
    " 条件、调用点及数据流只使用同一次获准读取的过程文本，不从函数池或类池展开其他成员。
    CHECK kind = 'FUNC' OR kind = 'METH'.
    DATA(reader) = NEW zcl_ai_repository( ).
    DATA(directory) = reader->get_object_info(
      input = VALUE #( object_type = kind object_name = name package_name = package_name )
      iv_include_transactions = abap_false iv_adt_lookup = abap_false ).
    CHECK directory-status = 'OK' AND lines( directory-objects ) = 1 AND directory-search_limited IS INITIAL.
    DATA(info) = directory-objects[ 1 ].
    CHECK info-object_name = name AND info-object_type = kind AND info-source_status = 'READABLE'
      AND info-source_target-object_name = name AND info-source_target-object_type = kind
      AND info-physical_include IS NOT INITIAL AND ( package_name IS INITIAL OR info-package_name = package_name ).
    DATA member TYPE string. DATA opener TYPE string. DATA host TYPE progname.
    IF kind = 'FUNC'.
      CHECK info-owner_type = 'FUGR'.
      opener = 'FUNCTION'. member = name.
      SELECT SINGLE pname FROM tfdir INTO host WHERE funcname = info-object_name.
      CHECK sy-subrc = 0.
    ELSE.
      CHECK info-owner_type = 'CLAS'.
      SPLIT name AT '=>' INTO DATA(cls) member.
      CHECK cls = info-owner_name.
      opener = 'METHOD'. host = cl_oo_classname_service=>get_classpool_name( CONV #( cls ) ).
    ENDIF.
    CHECK host IS NOT INITIAL AND zcl_ai_repository=>may_read_program( host ) = abap_true.
    DATA physical TYPE progname.
    SELECT SINGLE include FROM d010inc INTO physical WHERE master = host AND include = info-physical_include.
    CHECK sy-subrc = 0 AND physical = info-physical_include.
    DATA(page) = reader->read_object( iv_object_type = kind iv_object_name = name iv_max_lines = zcl_ai_repository=>gc_hard_max_lines ).
    CHECK page-success = abap_true AND page-object_type = kind AND page-object_name = name
      AND page-physical_include = physical AND page-include_name = physical AND page-source_sha256 IS NOT INITIAL
      AND page-range_complete = abap_true AND page-truncated IS INITIAL AND page-next_start_line = 0
      AND page-start_line = 1 AND page-end_line = page-total_lines AND page-returned_lines = page-total_lines
      AND page-physical_start_line > 0 AND page-physical_end_line - page-physical_start_line + 1 = page-returned_lines.
    " 只接受同一完整声明、终结语句与当前对象名。物理偏移单存，回读仍使用既有对象内行号。
    DATA doc TYPE ty_unit.
    SPLIT page-source AT cl_abap_char_utilities=>newline INTO TABLE doc-source.
    CHECK lines( doc-source ) = page-returned_lines.
    LOOP AT doc-source ASSIGNING FIELD-SYMBOL(<row>).
      DATA(prefix) = |{ sy-tabix } \||.
      DATA(len) = strlen( prefix ).
      IF strlen( <row> ) < len OR <row>(len) <> prefix. RETURN. ENDIF.
      <row> = <row>+len.
      IF <row> IS NOT INITIAL.
        IF <row>(1) <> ` `. RETURN. ENDIF.
        <row> = <row>+1.
      ENDIF.
    ENDLOOP.
    SCAN ABAP-SOURCE doc-source TOKENS INTO doc-tokens STATEMENTS INTO doc-statements WITHOUT TRMAC.
    CHECK sy-subrc = 0 AND lines( doc-statements ) >= 2.
    DATA(closer) = 'END' && opener.
    LOOP AT doc-statements INTO DATA(st).
      DATA(idx) = sy-tabix.
      IF st-from < 1 OR st-to < st-from OR st-to > lines( doc-tokens ). RETURN. ENDIF.
      DATA(head) = doc-tokens[ st-from ].
      IF head-row < 1 OR st-trow < head-row OR st-trow > page-returned_lines. RETURN. ENDIF.
      IF idx = 1.
        IF head-str <> opener OR st-to <= st-from OR st-terminator <> '.' OR doc-tokens[ st-from + 1 ]-str <> member. RETURN. ENDIF.
        DATA(first) = head-row.
        DATA(start_col) = head-col.
      ELSEIF idx = lines( doc-statements ).
        IF head-str <> closer OR st-from <> st-to OR st-terminator <> '.'. RETURN. ENDIF.
      ELSE.
        CASE head-str.
          WHEN 'FUNCTION' OR 'ENDFUNCTION' OR 'METHOD' OR 'ENDMETHOD' OR 'FORM' OR 'ENDFORM' OR 'MODULE' OR 'ENDMODULE'
            OR 'DEFINE' OR 'END-OF-DEFINITION' OR 'INCLUDE' OR 'TEST-SEAM' OR 'TEST-INJECTION' OR 'EXEC'. RETURN.
        ENDCASE.
      ENDIF.
    ENDLOOP.
    DATA(offset) = page-physical_start_line - 1.
    APPEND VALUE #( first = offset + first last = offset + st-trow col_from = start_col col_to = st-tcol + 1
                    kind = kind name = name stmt_index = 1 ) TO doc-scopes.
    window = VALUE #( page = page doc = doc package_name = info-package_name master = host
                      first = offset + first last = offset + st-trow ).
  ENDMETHOD.

  METHOD exact_unit_sites.
    " 只在已获准的过程窗口内定位显式调用。 Do not enter the compiler, target binding or graph expansion paths.
    result-status = 'INVALID_INPUT'. result-direction = 'OUTGOING'.
    result-message = 'Use one exact procedure, OUTGOING depth 1, no host or line, max_results 1..100.'.
    DATA(limit) = COND i( WHEN input-max_results = 0 THEN 20 ELSE input-max_results ).
    CHECK ( input-direction IS INITIAL OR to_upper( condense( input-direction ) ) = 'OUTGOING' )
      AND input-depth BETWEEN 0 AND 1 AND limit BETWEEN 1 AND 100 AND input-source_line = 0
      AND input-main_program IS INITIAL AND input-physical_include IS INITIAL.
    DATA(name) = to_upper( condense( input-object_name ) ).
    DATA(kind) = to_upper( condense( input-object_type ) ).
    DATA doc TYPE ty_source.
    DATA page TYPE zcl_ai_repository=>ty_read_result.
    DATA offset TYPE i.
    DATA window TYPE ty_window.
    IF kind = 'UNIT_FUNC' OR kind = 'UNIT_METH'.
      kind = kind+5.
      window = procedure_window( kind = kind name = name package_name = to_upper( condense( input-package_name ) ) ).
      result-status = 'INCOMPLETE_SOURCE'.
      result-message = 'No complete authorized procedure window. No call sites returned.'.
      CHECK window-first > 0.
      page = window-page. offset = page-physical_start_line - 1.
      doc-source = window-doc-source. doc-tokens = window-doc-tokens. doc-statements = window-doc-statements.
    ELSE.
      CHECK kind = 'FORM' AND input-package_name IS INITIAL.
      SPLIT name AT '=>' INTO TABLE DATA(parts).
      CHECK lines( parts ) = 2 AND parts[ 1 ] IS NOT INITIAL AND parts[ 2 ] IS NOT INITIAL
        AND name = parts[ 1 ] && '=>' && parts[ 2 ].
      repo = NEW #( ).
      page = repo->read_object( iv_object_type = 'FORM' iv_object_name = name iv_max_lines = 2000 ).
      IF page-success <> abap_true.
        result-status = 'SOURCE_UNAVAILABLE'. result-message = page-message. RETURN.
      ENDIF.
      result-status = 'INCOMPLETE_SOURCE'.
      result-message = 'The requested FORM must fit in one complete, verified active source window. No call sites returned.'.
      CHECK page-object_type = 'FORM' AND page-object_name = name AND page-physical_include = parts[ 1 ]
        AND page-range_complete = abap_true AND page-truncated IS INITIAL AND page-next_start_line = 0
        AND page-start_line > 0 AND page-end_line <= page-total_lines AND page-returned_lines BETWEEN 1 AND 2000
        AND page-physical_start_line = page-start_line AND page-physical_end_line = page-end_line
        AND page-end_line - page-start_line + 1 = page-returned_lines AND page-source_sha256 IS NOT INITIAL.
      SPLIT page-source AT cl_abap_char_utilities=>newline INTO TABLE doc-source.
      CHECK lines( doc-source ) = page-returned_lines.
      offset = page-start_line - 1.
      LOOP AT doc-source ASSIGNING FIELD-SYMBOL(<row>).
        DATA(prefix) = |{ offset + sy-tabix } \||.
        DATA(len) = strlen( prefix ).
        IF strlen( <row> ) < len OR <row>(len) <> prefix. RETURN. ENDIF.
        <row> = <row>+len.
        IF <row> IS NOT INITIAL.
          IF <row>(1) <> ` `. RETURN. ENDIF.
          <row> = <row>+1.
        ENDIF.
      ENDLOOP.
      SCAN ABAP-SOURCE doc-source TOKENS INTO doc-tokens STATEMENTS INTO doc-statements WITHOUT TRMAC.
      CHECK sy-subrc = 0 AND lines( doc-statements ) >= 2.
    ENDIF.
    DATA sites TYPE ty_contexts.
    DATA cut TYPE abap_bool.
    DATA chained TYPE abap_bool.
    LOOP AT doc-statements INTO DATA(st).
      DATA(idx) = sy-tabix.
      IF st-from < 1 OR st-from > st-to OR st-to > lines( doc-tokens ). RETURN. ENDIF.
      DATA(head) = doc-tokens[ st-from ].
      IF head-row < 1 OR st-trow < head-row OR st-trow > page-returned_lines. RETURN. ENDIF.
      IF kind <> 'FORM'.
        IF idx = 1 OR idx = lines( doc-statements ). CONTINUE. ENDIF.
      ELSEIF idx = 1.
        IF head-row <> 1 OR head-str <> 'FORM' OR st-to <= st-from
          OR doc-tokens[ st-from + 1 ]-str <> parts[ 2 ] OR st-terminator <> '.'. RETURN. ENDIF.
        CONTINUE.
      ELSEIF idx = lines( doc-statements ).
        IF st-trow <> page-returned_lines OR head-str <> 'ENDFORM' OR st-from <> st-to OR st-terminator <> '.'. RETURN. ENDIF.
        CONTINUE.
      ENDIF.
      CASE head-str.
        WHEN 'FORM' OR 'ENDFORM' OR 'DEFINE' OR 'END-OF-DEFINITION' OR 'EXEC' OR 'INCLUDE' OR 'TEST-SEAM' OR 'TEST-INJECTION'.
          RETURN.
      ENDCASE.
      " Chained statements share tokens. Do not present any segment as a standalone invocation.
      IF st-terminator <> '.'. chained = abap_true. CONTINUE. ENDIF.
      IF chained = abap_true. CLEAR chained. CONTINUE. ENDIF.
      CHECK st-to > st-from.
      DATA(pos) = st-from + 1.
      CASE head-str.
        WHEN 'CALL'.
          CASE doc-tokens[ pos ]-str.
            WHEN 'FUNCTION' OR 'CUSTOMER-FUNCTION' OR 'METHOD' OR 'BADI' OR 'TRANSACTION'.
              ADD 1 TO pos.
            WHEN OTHERS. CONTINUE.
          ENDCASE.
        WHEN 'PERFORM' OR 'SUBMIT'.
        WHEN OTHERS. CONTINUE.
      ENDCASE.
      CHECK pos <= st-to.
      DATA(op) = doc-tokens[ pos ].
      CHECK op-str <> '=' AND op-str <> '?=' AND op-str <> 'OF'.
      IF op-row < head-row OR op-row > st-trow. RETURN. ENDIF.
      IF lines( sites ) >= limit. cut = abap_true. CONTINUE. ENDIF.
      DATA(text) = source_slice( doc = doc st = st ).
      IF text IS INITIAL. RETURN. ENDIF.
      APPEND VALUE #( caller_id = kind && ':' && name main_program = window-master physical_include = page-physical_include
        start_line = offset + head-row end_line = offset + st-trow source_sha256 = page-source_sha256
        operand_line = offset + op-row operand_column = op-col + 1 status = 'LEXICAL_CALL_SITE'
        statement = text guards_partial = abap_true parameters_status = 'TARGET_NOT_READ' ) TO sites.
    ENDLOOP.
    result-status = 'OK'.
    result-message = 'Only explicit CALL FUNCTION/CUSTOMER-FUNCTION/METHOD/BADI/TRANSACTION, PERFORM and SUBMIT statements in this procedure. '
      && 'No chained calls, expression calls, target resolution, parameter binding, guards or execution evidence.'.
    result-root_id = kind && ':' && name.
    APPEND VALUE #( id = result-root_id object_type = kind object_name = name physical_include = page-physical_include
      main_program = window-master package_name = window-package_name state = 'LEXICAL_SITES_ONLY' source_status = 'READABLE'
      source_target = VALUE #( object_type = kind object_name = name start_line = page-start_line
        end_line = page-end_line max_lines = page-returned_lines ) ) TO result-nodes.
    result-contexts = sites.
    result-coverage-expanded_nodes = 1.
    result-coverage-verified_sites = lines( sites ).
    result-coverage-evidence_basis = |ACTIVE_{ kind }_EXPLICIT_CALL_SITES|.
    result-coverage-stop_reason = COND #( WHEN cut = abap_true THEN 'RESULT_LIMIT' ELSE 'LEXICAL_SITES_ONLY' ).
    IF cut = abap_true.
      APPEND VALUE #( node_id = result-root_id reason = 'RESULT_LIMIT' count = 1 ) TO result-coverage-issues.
    ENDIF.
  ENDMETHOD.

  METHOD procedure_root.
    DATA(name) = to_upper( condense( options-object_name ) ).
    DATA(main) = CONV progname( options-main_program ).
    DATA(physical) = CONV progname( options-physical_include ).
    IF main IS INITIAL OR main <> options-main_program OR options-main_program CA '*+?% ' OR
       physical <> options-physical_include OR options-physical_include CA '*+?% ' OR name CA '*+?% ' OR
       ( physical IS INITIAL AND ( name IS INITIAL OR options-source_line > 0 OR options-object_type = 'MODULE' ) ).
      graph-message = 'Specify main_program and exact name. For source_line or MODULE also give physical_include.'. RETURN.
    ENDIF.
    IF name IS NOT INITIAL.
      FIND REGEX '^[A-Z0-9_/][A-Z0-9_/-]*(:INPUT|:OUTPUT)?$' IN name.
      IF sy-subrc <> 0 OR ( options-object_type = 'FORM' AND name CS ':' ).
        graph-message = 'Supply the local routine name, not a method or program.'. RETURN.
      ENDIF.
    ENDIF.
    current-main_program = main.
    DATA(ctx) = compiler_for( VALUE #( physical = COND #( WHEN physical IS INITIAL THEN main ELSE physical ) ) ).
    IF ctx-issue IS NOT INITIAL.
      graph-status = 'CONTEXT_UNAVAILABLE'. graph-message = ctx-issue. RETURN.
    ENDIF.
    IF options-object_type = 'MODULE' OR options-source_line > 0.
      DATA(doc) = load_source( physical = physical kind = COND #( WHEN physical = main THEN 'PROG' ELSE 'INCL' ) ).
      IF doc IS NOT BOUND OR doc->issue IS NOT INITIAL.
        graph-status = 'SOURCE_UNAVAILABLE'. graph-message = 'Physical source unavailable in this scope.'. RETURN.
      ENDIF.
      LOOP AT doc->scopes INTO DATA(block) WHERE kind = options-object_type.
        IF options-source_line > 0 AND ( block-first > options-source_line OR block-last < options-source_line ). CONTINUE. ENDIF.
        IF name IS NOT INITIAL AND block-name <> name AND NOT ( block-kind = 'MODULE' AND
           ( block-name = name && ':INPUT' OR block-name = name && ':OUTPUT' ) ). CONTINUE. ENDIF.
        IF node IS NOT INITIAL.
          CLEAR node. graph-status = 'AMBIGUOUS'. graph-message = 'Specify the exact name and physical line.'. RETURN.
        ENDIF.
        node = local_node( doc = doc->* block = block main = main ).
      ENDLOOP.
      IF node IS INITIAL.
        graph-status = 'NOT_FOUND'. graph-message = 'No matching active routine at the requested location.'. RETURN.
      ENDIF.
      IF node-object_type = 'MODULE'. RETURN. ENDIF.
      name = node-object_name.
    ENDIF.
    node = form_target( ctx = ctx name = name ).
    IF node IS INITIAL OR ( physical IS NOT INITIAL AND node-physical_include <> physical ).
      CLEAR node. graph-status = 'CONTEXT_UNVERIFIED'.
      graph-message = 'No verified FORM definition in this active main program and source scope.'.
    ENDIF.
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

  METHOD task_boundary.
    " 远端、延迟和异步执行不建立本地同步边。参数区同名形参不算目的地。
    DATA(begin) = st-from + 2.
    IF doc-tokens[ st-from ]-str = 'CALL'.
      ADD 1 TO begin.
      IF begin > st-to. RETURN. ENDIF.
      CASE doc-tokens[ begin ]-str.
        WHEN 'IN' OR 'STARTING'. reason = 'DEFERRED_OR_REMOTE_FUNCTION'.
        WHEN 'DESTINATION'. reason = 'RFC_DESTINATION'.
      ENDCASE.
    ELSEIF doc-tokens[ st-from ]-str = 'SUBMIT'.
      LOOP AT doc-tokens INTO DATA(t) FROM begin TO st-to WHERE str = 'VIA'.
        IF sy-tabix < st-to AND doc-tokens[ sy-tabix + 1 ]-str = 'JOB'. reason = 'SUBMIT_VIA_JOB'. RETURN. ENDIF.
      ENDLOOP.
    ENDIF.
  ENDMETHOD.

  METHOD perform_issue.
    " 只接本地立即调用。延期、远程和动态目标必须保留边界。
    IF st-from < 1 OR st-to <= st-from OR doc-tokens[ st-from ]-str <> 'PERFORM'.
      reason = 'PERFORM_UNVERIFIED'. RETURN.
    ENDIF.
    DATA(operand) = doc-tokens[ st-from + 1 ].
    READ TABLE doc-calls INTO DATA(at_site) WITH TABLE KEY row = operand-row col = operand-col.
    IF st-terminator <> '.' OR ( sy-subrc = 0 AND at_site-chained = abap_true ).
      reason = 'CHAIN_PERFORM_UNVERIFIED'. RETURN.
    ENDIF.
    DATA(op) = operand-str.
    IF op CP '(*'. reason = 'DYNAMIC_PERFORM'. RETURN. ENDIF.
    IF op CS '('. reason = 'EXTERNAL_PERFORM'. RETURN. ENDIF.
    IF st-to > st-from + 1.
      CASE doc-tokens[ st-from + 2 ]-str.
        WHEN 'TABLES' OR 'USING' OR 'CHANGING'.
        WHEN 'IN'. reason = 'EXTERNAL_PERFORM'.
        WHEN 'ON'. reason = 'DEFERRED_PERFORM'.
        WHEN 'OF'. reason = 'DYNAMIC_PERFORM'.
        WHEN OTHERS. reason = 'PERFORM_UNVERIFIED'.
      ENDCASE.
    ENDIF.
  ENDMETHOD.

  METHOD incoming_form.
    DATA(main) = CONV progname( current-main_program ).
    DATA(ctx) = compiler_for( VALUE #( physical = CONV #( current-physical_include ) ) ).
    IF ctx-issue IS NOT INITIAL. issue( ctx-issue ). RETURN. ENDIF.
    DATA(full) = '\PR:' && main && '\FO:' && current-object_name.
    DATA: occurrences TYPE scr_refs, error TYPE abap_bool, abort TYPE abap_bool.
    ADD 1 TO binding_queries.
    IF binding_queries > 192. issue( 'BINDING_LIMIT' ). RETURN. ENDIF.
    ctx-instance->get_single_ref( EXPORTING p_full_name = full p_grade = cl_abap_compiler=>grade_properties
      IMPORTING p_result = occurrences p_error = error p_abort = abort EXCEPTIONS OTHERS = 1 ).
    IF sy-subrc <> 0 OR error = abap_true OR abort = abap_true. issue( 'FORM_BINDING_UNAVAILABLE' ). RETURN. ENDIF.
    " 编译器用于找候选。按物理操作数再次核对，避免把定义和宏展开当成直接调用。
    DATA inspected TYPE i.
    DATA hidden TYPE abap_bool.
    LOOP AT occurrences INTO DATA(ref) WHERE tag = 'FO' AND grade <> cl_abap_compiler=>grade_definition.
      ADD 1 TO inspected.
      IF inspected > 1000. issue( 'FORM_REFERENCE_LIMIT' ). RETURN. ENDIF.
      IF ref-statement IS NOT BOUND OR ref-statement->source_info IS NOT BOUND.
        issue( 'UNVERIFIED_SOURCE_POSITION' ). CONTINUE.
      ENDIF.
      DATA(physical) = CONV progname( ref-statement->source_info->name ).
      IF physical <> ref-statement->source_info->name. issue( 'UNVERIFIED_SOURCE_POSITION' ). CONTINUE. ENDIF.
      DATA(doc) = load_source( physical = physical kind = COND #( WHEN physical = main THEN 'PROG' ELSE 'INCL' ) ).
      IF doc IS NOT BOUND. RETURN. ENDIF.
      IF doc->issue IS NOT INITIAL.
        IF hidden IS INITIAL. issue( 'FORM_SOURCES_PARTIAL' ). hidden = abap_true. ENDIF.
        CONTINUE.
      ENDIF.
      READ TABLE doc->calls INTO DATA(position) WITH TABLE KEY row = ref-line col = ref-column.
      IF sy-subrc <> 0. issue( 'UNVERIFIED_SOURCE_POSITION' ). CONTINUE. ENDIF.
      DATA(found) = abap_false.
      LOOP AT doc->statements INTO DATA(st) FROM position-stmt TO position-stmt.
        DATA(first) = doc->tokens[ st-from ].
        IF first-row > ref-line. EXIT. ENDIF.
        CHECK first-str = 'PERFORM' AND st-to > st-from.
        DATA(op) = doc->tokens[ st-from + 1 ].
        CHECK op-row = ref-line AND op-col = ref-column AND op-str = current-object_name.
        found = abap_true.
        DATA(reason) = perform_issue( doc = doc->* st = st ).
        IF reason IS NOT INITIAL. issue( reason ). EXIT. ENDIF.
        DATA(args) = doc->info-source_target. args-start_line = first-row. args-end_line = st-trow.
        DATA(site) = VALUE zcl_ai_references=>ty_hit( relation = 'PERFORM' binding = 'LOCAL_FORM'
          caller_type = doc->info-object_type caller_name = physical package_name = doc->info-package_name
          start_line = first-row end_line = st-trow operand_line = op-row operand_column = op-col + 1 read_source_args = args ).
        DATA(owner) = owner_at( doc = doc->* hit = site main = main ).
        IF owner IS INITIAL.
          issue( 'CALLER_SCOPE_UNRESOLVED' ).
          owner = VALUE #( id = |UNRESOLVED_CALLER:{ main }:{ physical }| object_type = 'UNRESOLVED_CALLER'
            object_name = physical physical_include = physical package_name = doc->info-package_name state = 'CALLER_SCOPE_UNRESOLVED' ).
        ENDIF.
        add_site( other = owner hit = site ).
        IF halted = abap_true. RETURN. ENDIF.
        EXIT.
      ENDLOOP.
      IF found IS INITIAL. issue( 'UNVERIFIED_SOURCE_POSITION' ). ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD incoming.
    IF current-object_type = 'FORM'. incoming_form( ). RETURN. ENDIF.
    IF current-object_type = 'LOCAL_METH'. incoming_local( ). RETURN. ENDIF.
    " 引用工具已经验证了可见性、活动版本、操作数位置和绑定。
    TYPES: BEGIN OF ty_extra, owner TYPE ty_node, site TYPE zcl_ai_references=>ty_hit, END OF ty_extra.
    DATA: found TYPE zcl_ai_references=>ty_result, origins TYPE zcl_ai_references=>ty_origins,
          extra TYPE STANDARD TABLE OF ty_extra WITH EMPTY KEY.
    refs->find_bound( EXPORTING input = VALUE #( object_type = current-object_type object_name = current-object_name
                        package_name = options-package_name max_results = options-max_results )
                        reuse = COND abap_bool( WHEN current-level + 1 < options-depth THEN abap_true )
                      IMPORTING result = found origins = origins ).
    IF found-status <> 'OK'. issue( found-status ). RETURN. ENDIF.
    IF found-coverage-complete IS INITIAL. issue( found-coverage-stop_reason ). ENDIF.
    LOOP AT found-index_only INTO DATA(unverified). issue( unverified-reason ). ENDLOOP.
    LOOP AT found-references INTO DATA(site).
      DATA(doc) = load_source( physical = CONV #( site-caller_name ) kind = site-caller_type ).
      IF doc IS NOT BOUND. CONTINUE. ENDIF.
      IF doc->issue IS NOT INITIAL. issue( doc->issue ). CONTINUE. ENDIF.
      IF site-relation = 'SUBMIT' OR site-relation = 'CALL_FUNCTION'.
        READ TABLE doc->calls INTO DATA(indexed) WITH TABLE KEY row = site-operand_line col = site-operand_column - 1.
        IF sy-subrc <> 0 OR indexed-chained = abap_true. issue( 'UNVERIFIED_SOURCE_POSITION' ). CONTINUE. ENDIF.
        DATA(why) = task_boundary( doc = doc->* st = doc->statements[ indexed-stmt ] ).
        IF why IS NOT INITIAL. issue( why ). CONTINUE. ENDIF.
      ENDIF.
      DATA owner TYPE ty_node.
      CLEAR owner.
      " 同一物理点可能仅在部分宿主成立。逐点继承编译绑定，不按目录候选扩散。
      IF line_exists( origins[ physical = doc->physical row = site-operand_line
                              col = site-operand_column relation = site-relation ] ).
        owner = owner_at( doc = doc->* hit = site ).
        IF owner-object_type = 'LOCAL_METH' OR owner-object_type = 'FORM' OR owner-object_type = 'MODULE'.
          DATA(first_host) = abap_true.
          LOOP AT origins INTO DATA(origin) WHERE physical = doc->physical AND row = site-operand_line
              AND col = site-operand_column AND relation = site-relation.
            owner-main_program = origin-master.
            owner-id = |{ owner-object_type }:{ origin-master }:{ doc->physical }:{ owner-object_name }|.
            " 结果限额优先覆盖不同物理点，再补同点的其他宿主。额外留一项触发原截断提示。
            IF first_host = abap_true.
              add_site( other = owner hit = site ).
              IF halted = abap_true. RETURN. ENDIF.
              first_host = abap_false.
            ELSEIF lines( extra ) <= options-max_results.
              APPEND VALUE #( owner = owner site = site ) TO extra.
            ENDIF.
            IF origin-compiler IS BOUND AND lines( prepared ) < 12.
              INSERT VALUE #( master = origin-master instance = origin-compiler ) INTO TABLE prepared.
            ENDIF.
          ENDLOOP.
          CONTINUE.
        ENDIF.
      ENDIF.
      DATA home TYPE progname.
      CLEAR home.
      IF doc->info-object_type = 'PROG'. home = doc->physical.
      ELSEIF doc->info-owner_type <> 'CLAS'.
        DATA homes TYPE STANDARD TABLE OF progname WITH EMPTY KEY.
        SELECT DISTINCT master INTO TABLE homes UP TO 2 ROWS FROM d010inc WHERE include = doc->physical ORDER BY master.
        IF lines( homes ) = 1 AND zcl_ai_repository=>may_read_program( homes[ 1 ] ) = abap_true. home = homes[ 1 ]. ENDIF.
      ENDIF.
      owner = owner_at( doc = doc->* hit = site main = home ).
      " 类池内的局部实现沿用引用核验所用的活动类归属，不依赖 Include 的唯一宿主索引。
      IF owner-object_type = 'LOCAL_METH' AND site-relation = 'METHOD_CALL' AND doc->info-owner_type = 'CLAS'.
        DATA(pool) = cl_oo_classname_service=>get_classpool_name( CONV #( doc->info-owner_name ) ).
        IF zcl_ai_repository=>may_read_program( pool ) = abap_true. owner-main_program = pool. ENDIF.
      ENDIF.
      IF owner IS INITIAL.
        issue( 'CALLER_SCOPE_UNRESOLVED' ).
        owner-object_type = 'UNRESOLVED_CALLER'. owner-object_name = site-caller_name.
        owner-physical_include = site-caller_name. owner-package_name = site-package_name.
        owner-id = 'UNRESOLVED_CALLER:' && site-caller_name. owner-state = 'CALLER_SCOPE_UNRESOLVED'.
      ENDIF.
      add_site( other = owner hit = site ).
      IF halted = abap_true. EXIT. ENDIF.
    ENDLOOP.
    LOOP AT extra INTO DATA(branch).
      IF halted = abap_true. RETURN. ENDIF.
      add_site( other = branch-owner hit = branch-site ).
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

  METHOD dynamic_site.
    " 仅在已授权的出向过程内保留独立位置。依赖扫描和静态边预算不变。
    CHECK unit_doc IS NOT BOUND AND options-direction = 'OUTGOING' AND pos >= st-from AND pos <= st-to.
    IF lines( graph-dynamic_sites ) >= 8 OR lines( graph-dynamic_sites ) >= options-max_results.
      graph-dynamic_truncated = abap_true. RETURN.
    ENDIF.
    DATA(word) = doc-tokens[ pos ].
    DATA(head) = doc-tokens[ st-from ].
    DATA item TYPE ty_dynamic_site.
    item-reason = reason.
    item-operand = word-str.
    item-read_source_args = doc-info-source_target.
    item-read_source_args-start_line = head-row.
    item-read_source_args-end_line = st-trow.
    IF reason = 'DYNAMIC_PERFORM'.
      IF pos < st-to AND doc-tokens[ pos + 1 ]-str = 'OF'.
        item-boundary = 'INDEX_SELECTOR'.
      ELSEIF pos < st-to AND doc-tokens[ pos + 1 ]-str = 'IN'.
        item-boundary = 'EXTERNAL_PROGRAM'.
      ELSEIF pos < st-to AND doc-tokens[ pos + 1 ]-str = 'ON'.
        item-boundary = 'DEFERRED_PERFORM'.
      ENDIF.
    ELSEIF reason = 'DYNAMIC_FUNCTION' OR reason = 'DYNAMIC_SUBMIT'.
      item-boundary = task_boundary( doc = doc st = st ).
    ENDIF.
    item-site = context_for( caller = current-id callee = '' hit = VALUE #(
      relation = reason caller_name = doc-physical start_line = head-row end_line = st-trow
      operand_line = word-row operand_column = word-col + 1 ) ).
    item-candidate_status = 'UNRESOLVED'.
    IF item-site-status = 'STATIC_SITE'.
      " 已定位的是调用语句。动态方法仅在类和方法均为字面量时给出可回读的源码候选。
      item-site-status = 'DYNAMIC_SITE'.
      IF reason = 'DYNAMIC_METHOD' AND item-site-source_sha256 IS NOT INITIAL AND item-site-main_program IS NOT INITIAL.
        item-candidate = literal_method( item-operand ).
        IF item-candidate IS NOT INITIAL. item-candidate_status = 'LITERAL_METHOD_SOURCE'. ENDIF.
      ENDIF.
    ENDIF.
    APPEND item TO graph-dynamic_sites.
  ENDMETHOD.

  METHOD literal_method.
    " 仅接受 ('类名')=>('方法名')，不按接收者名、相似方法名或邻近赋值猜测实现。
    SPLIT operand AT '=>' INTO TABLE DATA(parts).
    CHECK lines( parts ) = 2.
    DATA(opening) = CONV string( '(''' ).
    DATA(closing) = CONV string( ''')' ).
    LOOP AT parts ASSIGNING FIELD-SYMBOL(<part>).
      DATA(n) = strlen( <part> ) - 4.
      IF n < 1 OR n > 30. RETURN. ENDIF.
      IF <part>(2) <> opening OR substring( val = <part> off = n + 2 ) <> closing. RETURN. ENDIF.
      <part> = to_upper( substring( val = <part> off = 2 len = n ) ).
      IF <part> CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/'. RETURN. ENDIF.
    ENDLOOP.
    DATA(qualified) = parts[ 1 ] && '=>' && parts[ 2 ].
    DATA(info) = identify( kind = 'METH' name = qualified ).
    CHECK info-owner_type = 'CLAS' AND info-owner_name = parts[ 1 ] AND info-object_name = qualified
      AND info-source_status = 'READABLE' AND info-physical_include IS NOT INITIAL
      AND info-source_target-object_type = 'METH' AND info-source_target-object_name = qualified
      AND ( options-package_name IS INITIAL OR options-package_name = info-package_name ).
    candidate = info-source_target.
  ENDMETHOD.

  METHOD classic_calls.
    DATA macro TYPE abap_bool.
    DATA fctx TYPE ty_compiler.
    DATA got_context TYPE abap_bool.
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
      IF first-type <> 'S' AND ( first-str CS '->(' OR first-str CS '=>(' ).
        issue( 'DYNAMIC_METHOD' ).
        dynamic_site( doc = doc st = st pos = st-from reason = 'DYNAMIC_METHOD' ).
      ENDIF.
      DATA(idx) = st-from + 1. CHECK idx <= st-to.
      DATA: kind TYPE string, name TYPE string, relation TYPE string.
      CLEAR: kind, name, relation.
      CASE first-str.
        WHEN 'PERFORM'.
          IF unit_doc IS BOUND.
            IF unit_master IS INITIAL OR doc-tokens[ idx ]-str CP '(*'.
              issue( 'PERFORM_NOT_EXPANDED' ).
            ELSE.
              LOOP AT doc-tokens INTO DATA(word) FROM idx TO st-to WHERE str = 'PROGRAM'.
                issue( 'EXTERNAL_PERFORM' ). EXIT.
              ENDLOOP.
            ENDIF.
            CONTINUE.
          ENDIF.
          DATA(problem) = perform_issue( doc = doc st = st ).
          IF problem IS NOT INITIAL.
            issue( problem ).
            IF problem = 'DYNAMIC_PERFORM'. dynamic_site( doc = doc st = st pos = idx reason = problem ). ENDIF.
            CONTINUE.
          ENDIF.
          IF got_context IS INITIAL. fctx = compiler_for( doc ). got_context = abap_true. ENDIF.
          IF fctx-issue IS NOT INITIAL. issue( fctx-issue ). CONTINUE. ENDIF.
          IF binding_queries >= 192. issue( 'BINDING_LIMIT' ). RETURN. ENDIF.
          DATA(fop) = doc-tokens[ idx ].
          DATA(fn) = form_target( ctx = fctx name = CONV #( fop-str ) ).
          IF fn IS INITIAL. issue( 'FORM_TARGET_UNRESOLVED' ). CONTINUE. ENDIF.
          DATA(fargs) = doc-info-source_target. fargs-start_line = first-row. fargs-end_line = st-trow.
          add_site( other = fn hit = VALUE #( relation = 'PERFORM' binding = 'LOCAL_FORM'
            caller_type = doc-info-object_type caller_name = doc-physical package_name = doc-info-package_name
            start_line = first-row end_line = st-trow operand_line = fop-row operand_column = fop-col + 1 read_source_args = fargs ) ).
          IF halted = abap_true. EXIT. ENDIF.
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
              IF operand_text CS '->(' OR operand_text CS '=>(' OR operand_text CP '(*'.
                issue( 'DYNAMIC_METHOD' ).
                dynamic_site( doc = doc st = st pos = idx + 1 reason = 'DYNAMIC_METHOD' ).
              ENDIF.
            ENDIF.
            CONTINUE.
          ENDIF.
          CHECK doc-tokens[ idx ]-str = 'FUNCTION'. ADD 1 TO idx. CHECK idx <= st-to.
          DATA(func) = doc-tokens[ idx ]-str.
          FIND REGEX '^''([A-Z0-9_/]+)''$' IN func IGNORING CASE SUBMATCHES name.
          IF sy-subrc <> 0.
            issue( 'DYNAMIC_FUNCTION' ).
            dynamic_site( doc = doc st = st pos = idx reason = 'DYNAMIC_FUNCTION' ).
            CONTINUE.
          ENDIF.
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
          IF name CP '(*'.
            issue( 'DYNAMIC_SUBMIT' ).
            dynamic_site( doc = doc st = st pos = idx reason = 'DYNAMIC_SUBMIT' ).
            CONTINUE.
          ENDIF.
          kind = 'PROG'. relation = 'SUBMIT'.
        WHEN OTHERS. CONTINUE.
      ENDCASE.
      IF unit_doc IS NOT BOUND.
        DATA(boundary) = task_boundary( doc = doc st = st ).
        IF boundary IS NOT INITIAL. issue( boundary ). CONTINUE. ENDIF.
      ENDIF.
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
          " 复用只省去再次编译。成员关系、权限、活动版本和上下文限额均按原路径复核。
          READ TABLE prepared INTO DATA(prior) WITH TABLE KEY master = master.
          IF sy-subrc = 0 AND prior-instance IS BOUND.
            <ctx>-instance = prior-instance.
          ELSE.
            CREATE OBJECT <ctx>-instance EXPORTING p_name = master EXCEPTIONS OTHERS = 1.
            IF sy-subrc <> 0. <ctx>-issue = 'COMPILER_UNAVAILABLE'. ENDIF.
          ENDIF.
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
    " 单元扫描只发布全局依赖，本地方法的候选留到全局候选之后再核对别名。
    " 调用层级仍按原序处理本地目标。两条路径共用原有查询次数上限。
    TYPES ty_entry LIKE LINE OF names.
    DATA ordered TYPE STANDARD TABLE OF ty_entry WITH EMPTY KEY.
    DATA local_entries LIKE ordered.
    LOOP AT names INTO DATA(item).
      CHECK item-tag = 'ME' OR unit_master IS NOT INITIAL AND item-tag = 'TY'.
      IF unit_doc IS BOUND AND item-tag = 'ME' AND item-full_name CP '\PR:*'.
        APPEND item TO local_entries.
      ELSE.
        APPEND item TO ordered.
      ENDIF.
    ENDLOOP.
    APPEND LINES OF local_entries TO ordered.
    LOOP AT ordered INTO DATA(entry).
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

  METHOD source_digest.
    IF doc->digest IS INITIAL.
      TRY.
          DATA(raw) = concat_lines_of( table = doc->source sep = cl_abap_char_utilities=>newline ).
          cl_abap_message_digest=>calculate_hash_for_char( EXPORTING if_algorithm = 'SHA256' if_data = raw
            IMPORTING ef_hashstring = DATA(digest) ).
          doc->digest = to_lower( digest ).
        CATCH cx_root. issue( 'SOURCE_DIGEST_UNAVAILABLE' ).
      ENDTRY.
    ENDIF.
    value = doc->digest.
  ENDMETHOD.

  METHOD source_slice.
    " 同一物理行可以有多条语句。按扫描器列坐标取原文，保留字面量及大小写。
    CHECK st-from > 0 AND st-to >= st-from AND st-to <= lines( doc-tokens ).
    DATA(first) = doc-tokens[ st-from ].
    CHECK first-row > 0 AND st-trow >= first-row AND st-trow <= lines( doc-source ) AND st-trow - first-row < 40.
    DO st-trow - first-row + 1 TIMES.
      DATA(row) = first-row + sy-index - 1.
      DATA(line) = CONV string( doc-source[ row ] ).
      DATA(lo) = COND i( WHEN row = first-row THEN first-col ELSE 0 ).
      DATA(hi) = COND i( WHEN row = st-trow THEN st-tcol + 1 ELSE strlen( line ) ).
      IF lo < 0 OR hi < lo OR hi > strlen( line ) OR strlen( text ) + hi - lo > 1600.
        CLEAR text. RETURN.
      ENDIF.
      IF row <> first-row. text = text && cl_abap_char_utilities=>newline. ENDIF.
      text = text && substring( val = line off = lo len = hi - lo ).
    ENDDO.
  ENDMETHOD.

  METHOD context_for.
    " 逐个调用点记录上下文，不能用调用边上第一处传参代表整条边。
    item-caller_id = caller. item-callee_id = callee.
    item-physical_include = hit-caller_name.
    item-operand_line = hit-operand_line. item-operand_column = hit-operand_column.
    item-start_line = hit-start_line. item-end_line = hit-end_line.
    item-status = 'SOURCE_POSITION_UNVERIFIED'.
    READ TABLE sources REFERENCE INTO DATA(doc) WITH TABLE KEY physical = CONV #( hit-caller_name ).
    CHECK sy-subrc = 0 AND doc->issue IS INITIAL.
    READ TABLE graph-nodes ASSIGNING FIELD-SYMBOL(<parent>) WITH KEY id = caller.
    CHECK sy-subrc = 0.
    item-main_program = <parent>-main_program.
    IF item-main_program IS INITIAL AND ( <parent>-object_type = 'FORM' OR <parent>-object_type = 'MODULE'
      OR <parent>-object_type = 'LOCAL_METH' ).
      item-status = 'MAIN_PROGRAM_UNRESOLVED'. RETURN.
    ENDIF.
    IF item-main_program IS INITIAL AND <parent>-object_type = 'FUNC'.
      SELECT SINGLE pname INTO <parent>-main_program FROM tfdir WHERE funcname = <parent>-object_name.
      item-main_program = <parent>-main_program.
    ELSEIF item-main_program IS INITIAL AND doc->info-owner_type = 'CLAS'.
      item-main_program = cl_oo_classname_service=>get_classpool_name( CONV #( doc->info-owner_name ) ).
    ENDIF.
    item-source_sha256 = source_digest( doc ).
    DATA(start_index) = 1.
    DATA(scope_start) = 0.
    DATA(scope_col) = 0.
    LOOP AT doc->scopes INTO DATA(scope) WHERE first <= hit-operand_line AND last >= hit-operand_line.
      IF scope-first = hit-operand_line AND hit-operand_column <= scope-col_from. CONTINUE. ENDIF.
      IF scope-last = hit-operand_line AND hit-operand_column > scope-col_to. CONTINUE. ENDIF.
      scope_start = scope-first. scope_col = scope-col_from. start_index = scope-stmt_index. EXIT.
    ENDLOOP.
    IF scope_start = 0 AND <parent>-object_type = 'EVENT'. scope_start = <parent>-source_target-start_line. ENDIF.
    " 这里只记录词法外层。跳转、可达性和完整路径仍由 TRACE_EXECUTION_PATH 核对。
    TYPES: BEGIN OF ty_frame, opener TYPE string, entries TYPE string_table, tests TYPE string_table,
             fallback TYPE abap_bool, END OF ty_frame.
    DATA stack TYPE STANDARD TABLE OF ty_frame WITH EMPTY KEY.
    DATA incomplete TYPE abap_bool.
    IF scope_start IS INITIAL. incomplete = abap_true. scope_start = hit-start_line. ENDIF.
    LOOP AT doc->statements INTO DATA(st) FROM start_index WHERE trow >= scope_start AND from > 0.
      DATA(head) = doc->tokens[ st-from ].
      IF head-row > hit-operand_line. EXIT. ENDIF.
      CHECK head-row >= scope_start AND ( head-row > scope_start OR head-col >= scope_col ).
      IF st-trow >= hit-operand_line AND ( head-row < hit-operand_line OR head-col < hit-operand_column )
          AND ( st-trow > hit-operand_line OR st-tcol + 1 >= hit-operand_column ).
        IF head-row <> hit-start_line OR st-trow <> hit-end_line OR st-terminator <> '.'.
          item-status = 'READ_EXACT_SOURCE_RANGE'. RETURN.
        ENDIF.
        item-statement = source_slice( doc = doc->* st = st ).
        IF item-statement IS INITIAL. item-status = 'READ_EXACT_SOURCE_RANGE'. RETURN. ENDIF.
        item-status = 'STATIC_SITE'.
        IF hit-relation = 'PERFORM'.
          read_form_args( EXPORTING doc = doc->* st = st callee = callee CHANGING item = item ).
        ENDIF.
        DATA(size) = 0.
        LOOP AT stack INTO DATA(frame).
          DATA(top) = boolc( sy-tabix = lines( stack ) ).
          " 条件里的调用发生于本臂求值期间，不可用当前臂的求值结果反证调用。
          IF top = abap_true AND ( head-str = 'ELSEIF' OR head-str = 'WHEN' ).
            frame-fallback = abap_true.
          ENDIF.
          LOOP AT frame-tests INTO DATA(test).
            DATA(matched) = boolc( sy-tabix = lines( frame-tests ) AND frame-fallback IS INITIAL ).
            DATA(outcome) = COND string( WHEN matched = abap_true THEN 'TRUE' ELSE 'FALSE' ).
            IF frame-opener = 'CASE'.
              outcome = COND #( WHEN matched = abap_true THEN 'MATCH' ELSE 'NO_MATCH' ).
            ENDIF.
            IF lines( item-guard_outcomes ) >= 24. incomplete = abap_true. EXIT. ENDIF.
            APPEND |{ outcome } { test }| TO item-guard_outcomes.
          ENDLOOP.
          LOOP AT frame-entries INTO DATA(entry).
            size = size + strlen( entry ).
            IF size <= 1300. APPEND entry TO item-guards. ELSE. incomplete = abap_true. EXIT. ENDIF.
          ENDLOOP.
        ENDLOOP.
        item-guards_partial = incomplete.
        RETURN.
      ENDIF.
      DATA(depth) = lines( stack ).
      IF depth > 64. incomplete = abap_true. CLEAR stack. CONTINUE. ENDIF.
      IF st-to > st-from AND ( doc->tokens[ st-from + 1 ]-str = '=' OR doc->tokens[ st-from + 1 ]-str = '?=' ). CONTINUE. ENDIF.
      CASE head-str.
        WHEN 'IF' OR 'CASE' OR 'LOOP' OR 'DO' OR 'WHILE' OR 'TRY'.
          APPEND VALUE #( opener = head-str ) TO stack. ADD 1 TO depth.
        WHEN 'ELSE' OR 'ELSEIF' OR 'WHEN' OR 'CATCH' OR 'CLEANUP'.
          IF depth = 0. incomplete = abap_true. CONTINUE. ENDIF.
          IF head-str = 'CATCH' AND st-to > st-from AND doc->tokens[ st-from + 1 ]-str = 'SYSTEM-EXCEPTIONS'.
            incomplete = abap_true. CONTINUE.
          ENDIF.
          IF head-str = 'CATCH' OR head-str = 'CLEANUP'.
            ASSIGN stack[ depth ] TO FIELD-SYMBOL(<branch>).
            DELETE <branch>-entries FROM 2.
          ENDIF.
        WHEN 'ENDIF' OR 'ENDCASE' OR 'ENDLOOP' OR 'ENDDO' OR 'ENDWHILE' OR 'ENDTRY'.
          IF depth > 0 AND head-str = 'END' && stack[ depth ]-opener.
            DELETE stack INDEX depth.
          ELSE. incomplete = abap_true. CLEAR stack. ENDIF.
          CONTINUE.
        WHEN 'SELECT'.
          IF st-to > st-from AND doc->tokens[ st-from + 1 ]-str <> 'SINGLE'. incomplete = abap_true. ENDIF.
          CONTINUE.
        WHEN 'INCLUDE' OR 'DEFINE' OR 'END-OF-DEFINITION' OR 'ENDSELECT' OR 'ENDAT' OR 'AT' OR 'PROVIDE'.
          incomplete = abap_true. CONTINUE.
        WHEN OTHERS. CONTINUE.
      ENDCASE.
      DATA(clause) = source_slice( doc = doc->* st = st ).
      IF clause IS INITIAL OR strlen( clause ) > 420.
        incomplete = abap_true. clause = head-str.
      ENDIF.
      IF lines( stack[ depth ]-entries ) >= 12.
        incomplete = abap_true. ASSIGN stack[ depth ] TO FIELD-SYMBOL(<long_branch>).
        DELETE <long_branch>-entries INDEX 2.
      ENDIF.
      ASSIGN stack[ depth ] TO FIELD-SYMBOL(<active>).
      IF head-str = 'ELSE' OR ( head-str = 'WHEN' AND st-to > st-from AND doc->tokens[ st-from + 1 ]-str = 'OTHERS' ).
        <active>-fallback = abap_true.
      ELSEIF head-str = 'IF' OR head-str = 'ELSEIF' OR head-str = 'WHEN'.
        IF lines( <active>-tests ) >= 12.
          incomplete = abap_true. DELETE <active>-tests INDEX 1.
        ENDIF.
        APPEND |{ head-str }@{ head-row }:{ head-col + 1 }| TO <active>-tests.
      ENDIF.
      APPEND |{ head-row }:{ head-col + 1 } { clause }| TO <active>-entries.
    ENDLOOP.
  ENDMETHOD.

  METHOD specialize_entry.
    " 只解释同一调用点的入口判定。仅限已绑定的单字符字面量和按值语义明确的字符形参。
    CHECK item-parameters_status = 'POSITIONAL' AND item-source_sha256 IS NOT INITIAL AND item-definition_sha256 IS NOT INITIAL.
    CHECK decl-stmt_index > 0 AND decl-stmt_index < lines( def-statements ).
    DATA(sig) = def-statements[ decl-stmt_index ].
    DATA(st) = def-statements[ decl-stmt_index + 1 ].
    CHECK st-from > 0 AND st-to = st-from + 3 AND st-to <= lines( def-tokens ) AND st-terminator = '.' AND st-trow <= decl-last.
    DATA(head) = def-tokens[ st-from ].
    CHECK head-str = 'IF' OR head-str = 'CHECK'.
    DATA(formal) = CONV string( def-tokens[ st-from + 1 ]-str ).
    DATA(operator) = def-tokens[ st-from + 2 ]-str.
    DATA(rhs) = CONV string( def-tokens[ st-to ]-str ).
    READ TABLE item-parameters INTO DATA(arg) WITH KEY formal = formal section = 'USING'.
    CHECK sy-subrc = 0 AND strlen( formal ) < 30.
    DATA(left) = arg-actual.
    CHECK left = '''X''' OR left = ''' '''.
    DATA(valid) = abap_false.
    DATA(first) = sig-from + 2.
    LOOP AT def-tokens INTO DATA(token) FROM first TO sig-to WHERE str = formal.
      DATA(idx) = sy-tabix.
      CHECK idx + 2 <= sig-to AND def-tokens[ idx + 1 ]-str = 'TYPE'.
      DATA(kind) = def-tokens[ idx + 2 ]-str.
      CHECK kind = 'C' OR kind = 'ABAP_BOOL' OR kind = 'XFELD'.
      valid = abap_true.
    ENDLOOP.
    CHECK valid = abap_true.
    IF operator = 'IS' AND rhs = 'INITIAL'.
      rhs = ''' '''. operator = '='.
    ENDIF.
    CHECK rhs = '''X''' OR rhs = ''' '''.
    DATA(hit) = boolc( left = rhs ).
    CASE operator.
      WHEN '<>' OR 'NE'. hit = boolc( left <> rhs ).
      WHEN '=' OR 'EQ'.
      WHEN OTHERS. RETURN.
    ENDCASE.
    DATA(raw) = source_slice( doc = def st = st ).
    CHECK raw IS NOT INITIAL AND strlen( raw ) <= 400.
    DATA(verdict) = COND string( WHEN hit = abap_true THEN 'TRUE' ELSE 'FALSE' ).
    APPEND |{ head-row }:{ head-col + 1 } { raw } [{ formal } = { left }] => { verdict } (static entry)| TO item-entry_conditions.
  ENDMETHOD.

  METHOD read_form_args.
    " 仅在分组和数量完全匹配时给出位置绑定。复杂声明保留两处原文入口。
    item-parameters_status = 'CHECK_SIGNATURE'.
    READ TABLE graph-nodes INTO DATA(target) WITH KEY id = callee.
    CHECK sy-subrc = 0 AND target-object_type = 'FORM'.
    READ TABLE sources REFERENCE INTO DATA(def) WITH TABLE KEY physical = CONV #( target-physical_include ).
    CHECK sy-subrc = 0 AND def->issue IS INITIAL.
    READ TABLE def->scopes INTO DATA(decl) WITH KEY kind = 'FORM' name = target-object_name first = target-source_target-start_line.
    CHECK sy-subrc = 0 AND decl-stmt_index > 0.
    DATA(sig) = def->statements[ decl-stmt_index ].
    item-definition_include = def->physical.
    item-definition_line = decl-first.
    item-definition_sha256 = source_digest( def ).
    DATA pairs TYPE ty_parameters.
    DATA group_name TYPE string.
    DATA i TYPE i.
    i = sig-from + 2.
    WHILE i <= sig-to.
      DATA(word) = def->tokens[ i ]-str.
      CASE word.
        WHEN 'USING' OR 'CHANGING' OR 'TABLES'. group_name = word.
        WHEN 'TYPE' OR 'LIKE' OR 'STRUCTURE'.
          ADD 1 TO i.
          IF i > sig-to. RETURN. ENDIF.
          CASE def->tokens[ i ]-str.
            WHEN 'REF' OR 'LINE' OR 'RANGE' OR 'TABLE' OR 'STANDARD' OR 'SORTED' OR 'HASHED' OR 'ANY'.
              RETURN.
          ENDCASE.
        WHEN OTHERS.
          IF group_name IS INITIAL OR word CA '()'. RETURN. ENDIF.
          APPEND VALUE #( section = group_name formal = word ) TO pairs.
      ENDCASE.
      ADD 1 TO i.
    ENDWHILE.
    CLEAR group_name.
    DATA(pos) = 0.
    i = st-from + 2.
    LOOP AT doc-tokens INTO DATA(actual) FROM i TO st-to.
      CASE actual-str.
        WHEN 'USING' OR 'CHANGING' OR 'TABLES'. group_name = actual-str.
        WHEN OTHERS.
          ADD 1 TO pos.
          IF pos > lines( pairs ) OR pairs[ pos ]-section <> group_name. RETURN. ENDIF.
          DATA(actual_name) = CONV string( actual-str ).
          IF strlen( actual_name ) >= 30.
            " 老版本 STOKES 可能截短长组件名。只按物理坐标补回完整的简单操作数。
            IF actual-row <= 0 OR actual-row > lines( doc-source ). RETURN. ENDIF.
            DATA(operand_line) = CONV string( doc-source[ actual-row ] ).
            IF actual-col >= strlen( operand_line ). RETURN. ENDIF.
            DATA(rest) = substring( val = operand_line off = actual-col ).
            FIND REGEX '^([A-Za-z0-9_/<>\-]+)([ ."]|$)' IN rest SUBMATCHES DATA(original).
            IF sy-subrc <> 0 OR strlen( original ) < strlen( actual_name ). RETURN. ENDIF.
            IF to_upper( substring( val = original len = strlen( actual_name ) ) ) <> actual_name. RETURN. ENDIF.
            actual_name = to_upper( original ).
          ENDIF.
          pairs[ pos ]-actual = actual_name.
          pairs[ pos ]-line = actual-row.
      ENDCASE.
    ENDLOOP.
    CHECK pos = lines( pairs ).
    item-parameters = pairs. item-parameters_status = 'POSITIONAL'.
    specialize_entry( EXPORTING def = def->* decl = decl CHANGING item = item ).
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
    DATA(detail) = context_for( caller = caller callee = callee hit = hit ).
    APPEND detail TO graph-contexts.
    IF detail-status <> 'STATIC_SITE'. issue( detail-status ). ENDIF.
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

