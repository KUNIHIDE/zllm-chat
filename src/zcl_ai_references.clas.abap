CLASS zcl_ai_references DEFINITION PUBLIC CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_input,
             object_type TYPE string, object_name TYPE string, package_name TYPE string, max_results TYPE i,
           END OF ty_input,
           BEGIN OF ty_hit,
             relation TYPE string, binding TYPE string, caller_type TYPE string, caller_name TYPE string, package_name TYPE string,
             start_line TYPE i, end_line TYPE i, operand_line TYPE i, operand_column TYPE i,
             read_source_args TYPE zcl_ai_repository=>ty_source_target,
           END OF ty_hit,
           ty_hits TYPE STANDARD TABLE OF ty_hit WITH EMPTY KEY,
           BEGIN OF ty_unverified,
             caller_type TYPE string, caller_name TYPE string, package_name TYPE string, reason TYPE string,
           END OF ty_unverified,
           ty_unverified_list TYPE STANDARD TABLE OF ty_unverified WITH EMPTY KEY,
           BEGIN OF ty_coverage,
             index_name TYPE string, scanned_callers TYPE i, verified_sites TYPE i,
             index_only_callers TYPE i, unresolved_sites TYPE i, complete TYPE abap_bool, stop_reason TYPE string,
           END OF ty_coverage,
           BEGIN OF ty_result,
             status TYPE string, message TYPE string, target TYPE zcl_ai_repository=>ty_object_info,
             candidates TYPE zcl_ai_repository=>ty_object_infos,
             references TYPE ty_hits, index_only TYPE ty_unverified_list, coverage TYPE ty_coverage,
           END OF ty_result.
    METHODS find_references IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
    " 只在调用图内传递逐点的核验依据，不进入工具回执。
    TYPES: BEGIN OF ty_origin,
             physical TYPE progname, row TYPE i, col TYPE i, relation TYPE string, master TYPE progname,
             compiler TYPE REF TO cl_abap_compiler,
           END OF ty_origin,
           ty_origins TYPE SORTED TABLE OF ty_origin WITH UNIQUE KEY physical row col relation master.
    METHODS find_bound IMPORTING input TYPE ty_input reuse TYPE abap_bool DEFAULT abap_false
                       EXPORTING result TYPE ty_result origins TYPE ty_origins.
    " 两个静态分析工具共用同一条活动源码调用判定规则。
    CLASS-METHODS classify_site IMPORTING ref TYPE scr_ref source TYPE seop_source_string
                                   target TYPE zcl_ai_repository=>ty_object_info
                          RETURNING VALUE(relation) TYPE string.
  PROTECTED SECTION.
    METHODS scan_sites IMPORTING source TYPE seop_source_string target TYPE zcl_ai_repository=>ty_object_info
                                 caller TYPE zcl_ai_repository=>ty_object_info
                                 remaining TYPE i
                       EXPORTING hits TYPE ty_hits reason TYPE string overflow TYPE abap_bool.
  PRIVATE SECTION.
    TYPES: BEGIN OF ty_context,
             master TYPE progname, refs TYPE scr_refs, reason TYPE string,
             checked TYPE abap_bool, compiler TYPE REF TO cl_abap_compiler,
           END OF ty_context,
           ty_contexts TYPE HASHED TABLE OF ty_context WITH UNIQUE KEY master.
    METHODS scan_oo IMPORTING full_name TYPE string target TYPE zcl_ai_repository=>ty_object_info
                              caller TYPE zcl_ai_repository=>ty_object_info source TYPE seop_source_string
                              remaining TYPE i collect TYPE abap_bool DEFAULT abap_false
                              reuse TYPE abap_bool DEFAULT abap_false
                    EXPORTING hits TYPE ty_hits reason TYPE string overflow TYPE abap_bool unresolved TYPE i
                    CHANGING contexts TYPE ty_contexts origins TYPE ty_origins OPTIONAL.
    METHODS compile_context IMPORTING master TYPE progname full_name TYPE string RETURNING VALUE(ctx) TYPE ty_context.
    METHODS bound_to_target IMPORTING compiler TYPE REF TO cl_abap_compiler ref TYPE scr_ref full_name TYPE string
                            RETURNING VALUE(bound) TYPE abap_bool.

    TYPES ty_names TYPE STANDARD TABLE OF progname WITH EMPTY KEY.
    TYPES ty_pools TYPE RANGE OF progname.
    TYPES: BEGIN OF ty_index,
             cross_type TYPE cross-type, idx_name TYPE cross-name, target TYPE string,
             oo_key TYPE wbcrossgt-name, oo_type TYPE wbcrossgt-otype,
           END OF ty_index.
    CLASS-METHODS package_pools IMPORTING pkg TYPE string RETURNING VALUE(result) TYPE ty_pools.
    CLASS-METHODS package_candidates IMPORTING idx TYPE ty_index pkg TYPE string
      CHANGING names TYPE ty_names stop_reason TYPE string.
    CLASS-METHODS prune_independent IMPORTING pkg TYPE string CHANGING page TYPE ty_names.
    CONSTANTS max_candidates TYPE i VALUE 1024.
    CONSTANTS max_callers TYPE i VALUE 64.
    CONSTANTS max_contexts TYPE i VALUE 32.
ENDCLASS.

CLASS zcl_ai_references IMPLEMENTATION.
  METHOD package_pools.
    " 这里只生成优先检查的主程序提示。包中其他对象仍走有界索引扫描。
    TYPES: BEGIN OF ty_owner,
             object TYPE tadir-object, name TYPE tadir-obj_name,
           END OF ty_owner.
    DATA: owners TYPE STANDARD TABLE OF ty_owner WITH EMPTY KEY,
          pool_name TYPE progname, area TYPE rs38l-area, main TYPE rs38l-include.
    SELECT object obj_name INTO TABLE owners UP TO 256 ROWS FROM tadir
      WHERE pgmid = 'R3TR' AND devclass = pkg AND delflag = space
        AND ( object = 'CLAS' OR object = 'INTF' OR object = 'FUGR' OR object = 'FUGS' OR object = 'FUGX' )
      ORDER BY object obj_name.
    LOOP AT owners INTO DATA(owner).
      CLEAR pool_name.
      CASE owner-object.
        WHEN 'CLAS'.
          pool_name = cl_oo_classname_service=>get_classpool_name( CONV #( owner-name ) ).
        WHEN 'INTF'.
          pool_name = cl_oo_classname_service=>get_interfacepool_name( CONV #( owner-name ) ).
        WHEN OTHERS.
          area = owner-name. CLEAR main.
          CALL FUNCTION 'FUNCTION_INCLUDE_CONCATENATE'
            CHANGING complete_area = area program = main EXCEPTIONS OTHERS = 1.
          CHECK sy-subrc = 0.
          pool_name = main.
      ENDCASE.
      IF pool_name IS NOT INITIAL.
        APPEND VALUE #( sign = 'I' option = 'EQ' low = pool_name ) TO result.
      ENDIF.
    ENDLOOP.
    " 空范围在 Open SQL 中等价于未限定，不得将所有 D010INC 都纳入优先集合。
    IF result IS INITIAL. APPEND VALUE #( sign = 'I' option = 'EQ' low = space ) TO result. ENDIF.
  ENDMETHOD.

  METHOD prune_independent.
    " 仅排除明确登记在其他包、且无活动增强覆盖的独立程序。未独立登记的物理成员仍交由仓库服务逐个解析。
    TYPES: BEGIN OF ty_lookup, name TYPE tadir-obj_name, inc TYPE enhincinx-enhinclude, END OF ty_lookup.
    DATA: lookup TYPE STANDARD TABLE OF ty_lookup WITH EMPTY KEY,
          foreign_entries TYPE SORTED TABLE OF tadir-obj_name WITH UNIQUE KEY table_line,
          enhancements TYPE SORTED TABLE OF enhincinx-enhinclude WITH UNIQUE KEY table_line.
    CHECK pkg IS NOT INITIAL AND page IS NOT INITIAL.
    LOOP AT page INTO DATA(physical).
      APPEND VALUE #( name = physical inc = physical ) TO lookup.
    ENDLOOP.
    SELECT obj_name INTO TABLE foreign_entries FROM tadir FOR ALL ENTRIES IN lookup
      WHERE pgmid = 'R3TR' AND object = 'PROG' AND obj_name = lookup-name AND devclass <> pkg.
    CHECK foreign_entries IS NOT INITIAL.
    SELECT enhinclude INTO TABLE enhancements FROM enhincinx FOR ALL ENTRIES IN lookup
      WHERE enhinclude = lookup-inc AND version = 'A' AND enhname <> space.
    LOOP AT page INTO physical.
      IF line_exists( foreign_entries[ table_line = physical ] ) AND NOT line_exists( enhancements[ table_line = physical ] ).
        DELETE page.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD package_candidates.
    " 仅用于全局首批已溢出的限包查询。独立程序和生成成员优先，D010INC 关系不是归属凭证。
    DATA(pools) = package_pools( pkg ).
    DATA: priority TYPE ty_names, page TYPE ty_names, after_name TYPE progname,
          selected TYPE HASHED TABLE OF progname WITH UNIQUE KEY table_line.
    DATA(fetch) = max_candidates + 1.
    IF idx-cross_type IS NOT INITIAL.
      SELECT DISTINCT include INTO TABLE priority UP TO fetch ROWS FROM cross
        WHERE type = idx-cross_type AND name = idx-idx_name AND state = space
          AND ( include IN ( SELECT obj_name FROM tadir
                WHERE pgmid = 'R3TR' AND object = 'PROG' AND devclass = pkg AND delflag = space )
             OR include IN pools OR include IN ( SELECT include FROM d010inc WHERE master IN pools )
             OR include IN ( SELECT enhinclude FROM enhincinx
                  WHERE version = 'A' AND enhname <> space AND enhname IN ( SELECT obj_name FROM tadir
                    WHERE pgmid = 'R3TR' AND object = 'ENHO' AND devclass = pkg AND delflag = space ) ) )
          ORDER BY include.
    ELSEIF idx-oo_type IS NOT INITIAL.
      SELECT DISTINCT include INTO TABLE priority UP TO fetch ROWS FROM wbcrossgt
        WHERE otype = idx-oo_type AND name = idx-oo_key
          AND ( include IN ( SELECT obj_name FROM tadir
                WHERE pgmid = 'R3TR' AND object = 'PROG' AND devclass = pkg AND delflag = space )
             OR include IN pools OR include IN ( SELECT include FROM d010inc WHERE master IN pools )
             OR include IN ( SELECT enhinclude FROM enhincinx
                  WHERE version = 'A' AND enhname <> space AND enhname IN ( SELECT obj_name FROM tadir
                    WHERE pgmid = 'R3TR' AND object = 'ENHO' AND devclass = pkg AND delflag = space ) ) )
          ORDER BY include.
    ELSE.
      SELECT DISTINCT include INTO TABLE priority UP TO fetch ROWS FROM wbcrossi
        WHERE otype = 'IC' AND name = idx-target AND state = space
          AND ( include IN ( SELECT obj_name FROM tadir
                WHERE pgmid = 'R3TR' AND object = 'PROG' AND devclass = pkg AND delflag = space )
             OR include IN pools OR include IN ( SELECT include FROM d010inc WHERE master IN pools )
             OR include IN ( SELECT enhinclude FROM enhincinx
                  WHERE version = 'A' AND enhname <> space AND enhname IN ( SELECT obj_name FROM tadir
                    WHERE pgmid = 'R3TR' AND object = 'ENHO' AND devclass = pkg AND delflag = space ) ) )
          ORDER BY include.
    ENDIF.
    " 主程序引用的公共 Include 可能独立登记在其他包，先去掉已知无关项。
    prune_independent( EXPORTING pkg = pkg CHANGING page = priority ).
    page = names.
    CLEAR names.
    LOOP AT priority INTO DATA(physical).
      IF lines( names ) >= max_candidates. RETURN. ENDIF.
      INSERT physical INTO TABLE selected.
      IF sy-subrc = 0. APPEND physical TO names. ENDIF.
    ENDLOOP.
    " 同一游标顺序，额外取一条仅判断是否还有下一页。最多四页元数据，逐项归属校验总量不增加。
    DO 4 TIMES.
      DATA(more) = boolc( lines( page ) > max_candidates ).
      IF more = abap_true.
        DELETE page INDEX fetch.
        after_name = page[ max_candidates ].
      ENDIF.
      prune_independent( EXPORTING pkg = pkg CHANGING page = page ).
      LOOP AT page INTO physical.
        IF line_exists( selected[ table_line = physical ] ). CONTINUE. ENDIF.
        IF lines( names ) >= max_candidates. RETURN. ENDIF.
        INSERT physical INTO TABLE selected.
        APPEND physical TO names.
      ENDLOOP.
      IF more <> abap_true. stop_reason = 'INDEX_EXHAUSTED'. RETURN. ENDIF.
      IF sy-index >= 4 OR lines( names ) >= max_candidates. RETURN. ENDIF.
      IF idx-cross_type IS NOT INITIAL.
        SELECT DISTINCT include INTO TABLE page UP TO fetch ROWS FROM cross
          WHERE type = idx-cross_type AND name = idx-idx_name AND state = space
            AND include > after_name ORDER BY include.
      ELSEIF idx-oo_type IS NOT INITIAL.
        SELECT DISTINCT include INTO TABLE page UP TO fetch ROWS FROM wbcrossgt
          WHERE otype = idx-oo_type AND name = idx-oo_key
            AND include > after_name ORDER BY include.
      ELSE.
        SELECT DISTINCT include INTO TABLE page UP TO fetch ROWS FROM wbcrossi
          WHERE otype = 'IC' AND name = idx-target AND state = space
            AND include > after_name ORDER BY include.
      ENDIF.
    ENDDO.
  ENDMETHOD.

  METHOD find_references.
    find_bound( EXPORTING input = input IMPORTING result = result ).
  ENDMETHOD.

  METHOD find_bound.
    CLEAR: result, origins.
    DATA(collect) = COND abap_bool( WHEN origins IS REQUESTED THEN abap_true ).
    DATA: names TYPE ty_names, physical TYPE progname,
          subc TYPE trdir-subc, kind TYPE string, cross_type TYPE cross-type, idx_name TYPE cross-name,
          source TYPE seop_source_string, hits TYPE ty_hits, reason TYPE string, overflow TYPE abap_bool.
    DATA: oo_key TYPE wbcrossgt-name, oo_type TYPE wbcrossgt-otype, full_name TYPE string,
          owner TYPE string, member TYPE string, iface TYPE string, contexts TYPE ty_contexts, unresolved TYPE i.
    DATA(repo) = NEW zcl_ai_repository( ).
    DATA(pkg) = to_upper( condense( input-package_name ) ).
    DATA(limit) = input-max_results.
    result-status = 'INVALID_INPUT'.
    IF limit < 0 OR limit > 100 OR strlen( pkg ) > 30 OR pkg CA '*+?% '.
      result-message = 'Use an exact caller package and max_results between 1 and 100 (0 = 20).'. RETURN.
    ENDIF.
    IF limit = 0. limit = 20. ENDIF.
    " 包限定引用方。标准函数允许作为客户包的查询目标。
    DATA(identity) = repo->get_object_info( VALUE #( object_type = input-object_type object_name = input-object_name ) ).
    result-status = identity-status. result-message = identity-message.
    IF identity-status <> 'OK'.
      IF identity-status = 'AMBIGUOUS'. result-candidates = identity-objects. ENDIF.
      RETURN.
    ENDIF.
    result-target = identity-objects[ 1 ].
    DATA(target_name) = result-target-object_name.
    DATA(fetch) = max_candidates + 1.
    CASE result-target-object_type.
      WHEN 'FUNC' OR 'PROG'.
        IF result-target-object_type = 'PROG'.
          SELECT SINGLE subc INTO subc FROM trdir WHERE name = target_name.
          IF sy-subrc <> 0 OR subc <> '1'.
            result-status = 'UNSUPPORTED'. result-message = 'SUBMIT lookup requires an executable report.'. RETURN.
          ENDIF.
          cross_type = 'R'.
        ELSE.
          cross_type = 'F'.
        ENDIF.
        idx_name = target_name.
        IF idx_name <> target_name.
          result-status = 'UNSUPPORTED'. result-message = 'The active CROSS index key cannot represent this full name.'. RETURN.
        ENDIF.
        result-coverage-index_name = 'CROSS'.
        SELECT DISTINCT include INTO TABLE names UP TO fetch ROWS FROM cross
          WHERE type = cross_type AND name = idx_name AND state = space ORDER BY include.
      WHEN 'INCL'.
        result-coverage-index_name = 'WBCROSSI'.
        " INCLUDE 是直接引用方；MASTER 可以是上层编译主程序。
        SELECT DISTINCT include INTO TABLE names UP TO fetch ROWS FROM wbcrossi
          WHERE otype = 'IC' AND name = target_name AND state = space ORDER BY include.
      WHEN 'CLAS' OR 'INTF' OR 'METH'.
        oo_type = 'TY'. oo_key = target_name.
        IF result-target-object_type = 'METH'.
          oo_type = 'ME'.
          SPLIT target_name AT '=>' INTO owner member.
          IF member CS '~'.
            SPLIT member AT '~' INTO iface member.
            oo_key = owner && '\IN:' && iface && '\ME:' && member.
          ELSE.
            oo_key = owner && '\ME:' && member.
          ENDIF.
        ENDIF.
        full_name = '\TY:' && oo_key.
        result-coverage-index_name = 'WBCROSSGT'.
        " ED1 的 OO 索引只给出候选 Include，没有活动标志或源代码行号。
        SELECT DISTINCT include INTO TABLE names UP TO fetch ROWS FROM wbcrossgt
          WHERE otype = oo_type AND name = oo_key ORDER BY include.
      WHEN OTHERS.
        result-status = 'UNSUPPORTED'. RETURN.
    ENDCASE.
    result-coverage-stop_reason = 'INDEX_EXHAUSTED'.
    IF lines( names ) > max_candidates.
      result-coverage-stop_reason = 'INDEX_LIMIT'.
      IF pkg IS INITIAL.
        DELETE names INDEX fetch.
      ELSE.
        DATA(idx) = VALUE ty_index( cross_type = cross_type idx_name = idx_name target = target_name
          oo_key = oo_key oo_type = oo_type ).
        package_candidates( EXPORTING idx = idx pkg = pkg CHANGING names = names stop_reason = result-coverage-stop_reason ).
      ENDIF.
    ENDIF.
    LOOP AT names INTO physical.
      " 在读取正文或公开名称前，按活动物理对象检查自身归属和权限。
      SELECT SINGLE subc INTO subc FROM trdir WHERE name = physical.
      CHECK sy-subrc = 0.
      IF subc = 'I'. kind = 'INCL'. ELSE. kind = 'PROG'. ENDIF.
      DATA(resolved) = repo->get_object_info( VALUE #( object_type = kind object_name = physical package_name = pkg ) ).
      CHECK resolved-status = 'OK'.
      DATA(caller) = resolved-objects[ 1 ].
      IF result-coverage-scanned_callers >= max_callers.
        result-coverage-stop_reason = 'SCAN_LIMIT'. EXIT.
      ENDIF.
      ADD 1 TO result-coverage-scanned_callers.
      CLEAR: source, hits, overflow, reason.
      READ REPORT physical INTO source STATE 'A'.
      IF sy-subrc <> 0.
        reason = 'READ_FAILURE'.
      ELSEIF lines( source ) > 50000.
        reason = 'SOURCE_LINE_LIMIT'.
      ELSEIF full_name IS NOT INITIAL.
        scan_oo( EXPORTING full_name = full_name source = source target = result-target caller = caller
                           remaining = limit - lines( result-references ) collect = collect reuse = reuse
                 IMPORTING hits = hits reason = reason overflow = overflow unresolved = unresolved
                 CHANGING contexts = contexts origins = origins ).
        ADD unresolved TO result-coverage-unresolved_sites.
      ELSE.
        scan_sites( EXPORTING source = source target = result-target caller = caller
                              remaining = limit - lines( result-references )
                    IMPORTING hits = hits reason = reason overflow = overflow ).
      ENDIF.
      APPEND LINES OF hits TO result-references.
      IF reason IS NOT INITIAL.
        APPEND VALUE #( caller_type = kind caller_name = physical package_name = caller-package_name reason = reason )
          TO result-index_only.
      ENDIF.
      IF overflow = abap_true. result-coverage-stop_reason = 'RESULT_LIMIT'. EXIT. ENDIF.
    ENDLOOP.
    result-coverage-verified_sites = lines( result-references ).
    result-coverage-index_only_callers = lines( result-index_only ).
    IF result-coverage-stop_reason = 'INDEX_EXHAUSTED'.
      IF result-index_only IS INITIAL. result-coverage-complete = abap_true.
      ELSE. result-coverage-stop_reason = 'UNVERIFIED_INDEX_ENTRIES'. ENDIF.
    ENDIF.
    IF result-coverage-complete IS INITIAL.
      result-message = |Incomplete reference coverage ({ result-coverage-stop_reason }). |
        && 'Only verified sites are listed. An empty list does not prove absence.'.
    ENDIF.
  ENDMETHOD.

  METHOD compile_context.
    DATA compiler TYPE REF TO cl_abap_compiler.
    DATA: error TYPE abap_bool, abort TYPE abap_bool, inactive TYPE progname.
    ctx-master = master.
    " 不混用活动源码与可能含草稿的编译上下文。这里不保存或重新生成索引。
    SELECT SINGLE progname INTO inactive FROM reposrc WHERE progname = master AND r3state = 'I'.
    IF sy-subrc <> 0.
      SELECT SINGLE r~progname INTO inactive FROM d010inc AS i INNER JOIN reposrc AS r
        ON r~progname = i~include WHERE i~master = master AND r~r3state = 'I'.
    ENDIF.
    IF inactive IS NOT INITIAL. ctx-reason = 'INACTIVE_COMPILER_CONTEXT'. RETURN. ENDIF.
    CREATE OBJECT compiler EXPORTING p_name = master EXCEPTIONS OTHERS = 1.
    IF sy-subrc <> 0. ctx-reason = 'COMPILER_UNAVAILABLE'. RETURN. ENDIF.
    DATA(grade) = cl_abap_compiler=>grade_direct.
    IF full_name CS '\ME:'. grade = cl_abap_compiler=>grade_properties. ENDIF.
    compiler->get_single_ref( EXPORTING p_full_name = full_name p_grade = grade
                              IMPORTING p_result = ctx-refs p_error = error p_abort = abort
                              EXCEPTIONS object_not_found = 1 ref_not_found = 2 OTHERS = 3 ).
    IF sy-subrc <> 0 OR error = abap_true OR abort = abap_true.
      CLEAR ctx-refs. ctx-reason = 'COMPILER_BINDING_UNAVAILABLE'. RETURN.
    ENDIF.
    ctx-compiler = compiler.
    " SP03 将别名调用归为 properties；仅在该操作数可沿编译器绑定链回到目标时采信。
    DATA checks TYPE i.
    LOOP AT ctx-refs ASSIGNING FIELD-SYMBOL(<ref>) WHERE grade = cl_abap_compiler=>grade_properties.
      ADD 1 TO checks.
      IF checks > 256 OR bound_to_target( compiler = compiler ref = <ref> full_name = full_name ) IS INITIAL.
        <ref>-tag = cl_abap_compiler=>tag_unknown.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD bound_to_target.
    DATA: current TYPE string, parent TYPE string, error TYPE abap_bool, abort TYPE abap_bool.
    CHECK ref-statement IS BOUND AND ref-statement->source_info IS BOUND.
    CHECK ref-line > 0 AND ref-column >= 0.
    compiler->get_full_name_for_position(
      EXPORTING p_include = CONV #( ref-statement->source_info->name ) p_line = ref-line p_column = ref-column
      IMPORTING p_full_name = current p_error = error p_abort = abort EXCEPTIONS OTHERS = 1 ).
    CHECK sy-subrc = 0 AND error IS INITIAL AND abort IS INITIAL.
    DO 8 TIMES.
      IF current = full_name. bound = abap_true. RETURN. ENDIF.
      IF current IS INITIAL. RETURN. ENDIF.
      CLEAR parent.
      compiler->get_alias_full_name( EXPORTING p_full_name = current IMPORTING p_alias_full_name = parent
                                     EXCEPTIONS OTHERS = 1 ).
      IF sy-subrc <> 0 OR parent IS INITIAL OR parent = current. RETURN. ENDIF.
      current = parent.
    ENDDO.
  ENDMETHOD.

  METHOD scan_oo.
    TYPES: BEGIN OF ty_position,
             row TYPE i, col TYPE i,
           END OF ty_position,
           ty_positions TYPE SORTED TABLE OF ty_position WITH UNIQUE KEY row col.
    DATA: masters TYPE ty_names, program TYPE progname, binding TYPE string, seen TYPE abap_bool,
          repo TYPE REF TO zcl_ai_repository,
          positions TYPE ty_positions, first_positions TYPE ty_positions, gaps TYPE ty_positions.
    FIELD-SYMBOLS <ctx> TYPE ty_context.
    CLEAR: hits, reason, overflow, unresolved.
    program = caller-object_name.
    IF caller-owner_type = 'CLAS'.
      APPEND cl_oo_classname_service=>get_classpool_name( CONV #( caller-owner_name ) ) TO masters.
    ELSEIF caller-owner_type = 'INTF'.
      APPEND cl_oo_classname_service=>get_interfacepool_name( CONV #( caller-owner_name ) ) TO masters.
    ELSEIF caller-object_type = 'INCL'.
      " 与调用层级相同，逐个绑定物理源和编译宿主。索引只证明归属候选，不授予读取权限。
      DATA(fetch) = max_contexts + 1.
      SELECT DISTINCT master INTO TABLE masters UP TO fetch ROWS FROM d010inc
        WHERE include = program ORDER BY master.
      IF masters IS INITIAL. reason = 'NO_UNIQUE_COMPILER_CONTEXT'. RETURN. ENDIF.
      IF lines( masters ) > max_contexts. reason = 'COMPILER_CONTEXT_LIMIT'. ENDIF.
      IF lines( masters ) > 1. repo = NEW zcl_ai_repository( ). ENDIF.
    ELSE.
      APPEND program TO masters.
    ENDIF.
    binding = 'STATIC_TYPE'.
    IF target-object_type = 'METH'.
      IF target-owner_type = 'INTF'. binding = 'INTERFACE_DECLARATION'.
      ELSE. binding = 'CLASS_DECLARATION'. ENDIF.
    ENDIF.
    LOOP AT masters INTO DATA(master) TO max_contexts.
      READ TABLE contexts ASSIGNING <ctx> WITH TABLE KEY master = master.
      DATA(missing) = COND abap_bool( WHEN sy-subrc <> 0 THEN abap_true ).
      IF missing = abap_true AND lines( contexts ) >= max_contexts.
        reason = 'COMPILER_CONTEXT_LIMIT'. CONTINUE.
      ENDIF.
      " 首次来自单宿主扫描的编译结果，进入共享文件时仍须核实活动宿主身份。
      IF repo IS BOUND AND ( missing = abap_true OR <ctx>-checked IS INITIAL ).
        DATA(host) = repo->get_object_info( VALUE #( object_type = 'PROG' object_name = master ) ).
        IF host-status <> 'OK' OR lines( host-objects ) <> 1 OR host-objects[ 1 ]-source_status <> 'READABLE'.
          IF reason IS INITIAL. reason = 'COMPILER_CONTEXT_UNAVAILABLE'. ENDIF.
          CONTINUE.
        ENDIF.
      ELSEIF missing = abap_true AND zcl_ai_repository=>may_read_program( master ) <> abap_true.
        IF reason IS INITIAL. reason = 'COMPILER_CONTEXT_UNAVAILABLE'. ENDIF.
        CONTINUE.
      ENDIF.
      IF missing = abap_true.
        INSERT compile_context( master = master full_name = full_name ) INTO TABLE contexts ASSIGNING <ctx>.
        " 普通引用查询不保留编译器。仅为本次二层调用图保留有界的复用机会。
        IF collect IS INITIAL OR reuse IS INITIAL OR repo IS NOT BOUND OR lines( contexts ) > 12.
          CLEAR <ctx>-compiler.
        ENDIF.
      ENDIF.
      IF repo IS BOUND. <ctx>-checked = abap_true. ENDIF.
      IF <ctx>-reason IS NOT INITIAL.
        IF reason IS INITIAL. reason = <ctx>-reason. ENDIF.
        CONTINUE.
      ENDIF.
      CLEAR: seen, positions.
      LOOP AT <ctx>-refs INTO DATA(ref).
        CHECK ref-statement IS BOUND AND ref-statement->source_info IS BOUND.
        CHECK ref-statement->source_info->name = program.
        seen = abap_true.
        CHECK ref-grade <> cl_abap_compiler=>grade_definition.
        DATA(relation) = classify_site( ref = ref source = source target = target ).
        IF relation = 'DECLARATION_ONLY'. CONTINUE. ENDIF.
        DATA(column) = ref-column + 1.
        IF relation IS INITIAL.
          INSERT VALUE #( row = ref-line col = column ) INTO TABLE gaps.
          CONTINUE.
        ENDIF.
        " 本次只查一个目标、一个物理调用方。重复宿主命中不消耗结果额度。
        INSERT VALUE #( row = ref-line col = column ) INTO TABLE positions.
        DATA(duplicate) = COND abap_bool( WHEN line_exists( hits[ operand_line = ref-line
          operand_column = column relation = relation ] ) THEN abap_true ).
        IF duplicate IS INITIAL AND lines( hits ) >= remaining. overflow = abap_true. EXIT. ENDIF.
        IF collect = abap_true AND repo IS BOUND.
          INSERT VALUE #( physical = program row = ref-line col = column relation = relation
                          master = master compiler = <ctx>-compiler ) INTO TABLE origins.
        ENDIF.
        IF duplicate = abap_true. CONTINUE. ENDIF.
        DATA(args) = caller-source_target.
        args-start_line = ref-statement->start_line. args-end_line = ref-statement->end_line.
        APPEND VALUE #( relation = relation binding = binding caller_type = caller-object_type caller_name = program
                        package_name = caller-package_name start_line = args-start_line end_line = args-end_line
                        operand_line = ref-line operand_column = column read_source_args = args ) TO hits.
      ENDLOOP.
      IF overflow = abap_true. EXIT. ENDIF.
      " 返回至少在一个合法宿主核实的物理点。不同宿主绑定有差异时不能宣称完整。
      IF seen IS INITIAL AND reason IS INITIAL. reason = 'NO_VERIFIED_STATIC_SITE'. ENDIF.
      IF master = masters[ 1 ].
        first_positions = positions.
      ELSEIF positions <> first_positions AND reason IS INITIAL.
        reason = 'HOST_BINDING_DIFFERENCE'.
      ENDIF.
    ENDLOOP.
    unresolved = lines( gaps ).
    IF unresolved > 0 AND reason IS INITIAL. reason = 'UNVERIFIED_SOURCE_POSITIONS'. ENDIF.
  ENDMETHOD.

  METHOD classify_site.
    DATA: token TYPE string, prefix TYPE string, suffix TYPE string, keyword TYPE string, idx TYPE i.
    CHECK ref-statement IS BOUND.
    DATA(first) = ref-statement->start_line.
    DATA(last) = ref-statement->end_line.
    CHECK first >= 1 AND last <= lines( source ) AND ref-line >= first AND ref-line <= last.
    DATA(line) = to_upper( source[ ref-line ] ).
    CHECK ref-column >= 0 AND ref-column < strlen( line ).
    DATA(head) = to_upper( source[ first ] ).
    idx = ref-statement->start_column. CHECK idx >= 0 AND idx < strlen( head ).
    head = substring( val = head off = idx ).
    FIND FIRST OCCURRENCE OF REGEX '^ *([A-Z-]+)' IN head SUBMATCHES keyword.
    IF target-object_type = 'METH' AND
       ( keyword = 'METHOD' OR keyword = 'METHODS' OR keyword = 'CLASS-METHODS' OR keyword = 'ALIASES' ).
      relation = 'DECLARATION_ONLY'. RETURN.
    ENDIF.
    suffix = substring( val = line off = ref-column ).
    FIND FIRST OCCURRENCE OF REGEX '^([A-Z0-9_/#]+)' IN suffix SUBMATCHES token.
    CHECK sy-subrc = 0.
    " 核对活动物理行上的操作数。不同接收者的同名方法由编译器区分。
    IF target-object_type = 'METH'.
      CHECK ref-tag = 'ME' AND token = to_upper( ref-name ).
      DATA(after) = substring( val = suffix off = strlen( token ) ).
      IF after CP '(*'.
        relation = 'METHOD_CALL'.
      ELSEIF keyword = 'CALL'.
        " 经典 CALL METHOD / CALL BADI 允许关键字之间换行、出现行尾注释。
        DATA(words) = head.
        idx = first.
        DO.
          SPLIT words AT '"' INTO words DATA(comment).
          CONDENSE words.
          IF ( words <> 'CALL' AND words <> 'CALL:' ) OR idx >= ref-line. EXIT. ENDIF.
          ADD 1 TO idx.
          DATA(next_line) = to_upper( source[ idx ] ).
          IF next_line CP '#**'. CONTINUE. ENDIF.
          words = words && ' ' && next_line.
        ENDDO.
        " 冒号可紧跟 METHOD 或 CALL。操作数仍须通过上面的编译器绑定和列号核对。
        FIND REGEX '^CALL[ :]+(METHOD|BADI)([ :]|$)' IN words.
        IF sy-subrc = 0.
          relation = 'METHOD_CALL'.
        ENDIF.
      ENDIF.
      RETURN.
    ENDIF.
    " 编译器无法确认的绑定也可能恰巧同名，不应计作已验证的类型引用。
    CHECK ref-tag = 'TY'.
    DATA(type_key) = '\TY:' && target-object_name.
    CHECK token = target-object_name OR token = '#' AND ref-full_name = type_key.
    DATA(static_access) = token && '=>*'.
    DATA(interface_access) = token && '~*'.
    prefix = substring( val = line len = ref-column ).
    IF ref-line > first.
      idx = ref-line - 1. prefix = to_upper( source[ idx ] ) && ' ' && prefix.
    ENDIF.
    CONDENSE prefix.
    IF keyword = 'INTERFACES'.
      " 同一条语句也可出现在接口内；此时是包含父接口。
      relation = 'INTERFACE_INCLUSION'.
      idx = first.
      WHILE idx > 0.
        DATA(enclosing) = to_upper( condense( source[ idx ] ) ).
        IF enclosing CP 'INTERFACE *' AND enclosing NP '* LOAD.'. EXIT. ENDIF.
        IF enclosing CP 'CLASS *' AND enclosing CS ' DEFINITION'.
          relation = 'INTERFACE_IMPLEMENTATION'. EXIT.
        ENDIF.
        idx = idx - 1.
      ENDWHILE.
    ELSEIF prefix CP '*INHERITING FROM'. relation = 'INHERITANCE'.
    ELSEIF prefix CP '* NEW' OR prefix = 'NEW' OR keyword = 'CREATE' AND prefix CP '* TYPE'.
      relation = 'CREATE_INSTANCE'.
    ELSEIF suffix CP static_access OR suffix CP interface_access.
      relation = 'MEMBER_QUALIFIER'.
    ELSEIF token <> '#'. relation = 'TYPE_REFERENCE'.
    ENDIF.
  ENDMETHOD.

  METHOD scan_sites.
    DATA: tokens TYPE STANDARD TABLE OF stokes WITH EMPTY KEY, statements TYPE STANDARD TABLE OF sstmnt WITH EMPTY KEY,
          macro TYPE abap_bool, idx TYPE i, relation TYPE string, remote TYPE abap_bool.
    CLEAR: hits, reason, overflow.
    SCAN ABAP-SOURCE source TOKENS INTO tokens STATEMENTS INTO statements WITHOUT TRMAC.
    IF sy-subrc > 1. reason = 'SCAN_FAILURE'. RETURN. ENDIF.
    LOOP AT statements INTO DATA(stmt).
      CHECK stmt-from > 0 AND stmt-to >= stmt-from.
      DATA(first) = tokens[ stmt-from ].
      IF first-str = 'DEFINE'. macro = abap_true. CONTINUE. ENDIF.
      IF first-str = 'END-OF-DEFINITION'. CLEAR macro. CONTINUE. ENDIF.
      CHECK macro IS INITIAL.
      idx = stmt-from + 1.
      CHECK idx <= stmt-to.
      CASE target-object_type.
        WHEN 'FUNC'.
          CHECK first-str = 'CALL' AND tokens[ idx ]-str = 'FUNCTION'.
          ADD 1 TO idx. CHECK idx <= stmt-to.
          CHECK to_upper( tokens[ idx ]-str ) = |'{ target-object_name }'|.
          " 显式 RFC 目的地只证明调用同名远端函数。形参名 DESTINATION 不算目的地。
          CLEAR remote.
          DATA(tail) = idx + 1.
          LOOP AT tokens INTO DATA(tok) FROM tail TO stmt-to.
            CASE tok-str.
              WHEN 'EXPORTING' OR 'IMPORTING' OR 'CHANGING' OR 'TABLES' OR 'EXCEPTIONS' OR 'PARAMETER-TABLE'. EXIT.
              WHEN 'DESTINATION'. remote = abap_true. EXIT.
            ENDCASE.
          ENDLOOP.
          IF remote = abap_true. CONTINUE. ENDIF.
          relation = 'CALL_FUNCTION'.
        WHEN 'PROG'.
          CHECK first-str = 'SUBMIT' AND tokens[ idx ]-str = target-object_name.
          relation = 'SUBMIT'.
        WHEN 'INCL'.
          CHECK first-str = 'INCLUDE' AND tokens[ idx ]-str = target-object_name.
          IF idx <> stmt-to.
            CHECK stmt-to = idx + 2.
            CHECK tokens[ idx + 1 ]-str = 'IF' AND tokens[ idx + 2 ]-str = 'FOUND'.
          ENDIF.
          relation = 'INCLUDE'.
      ENDCASE.
      " 多读一个已核实的位置才能认定结果溢出；列号用于区分同一行的两处引用。
      IF lines( hits ) >= remaining. overflow = abap_true. RETURN. ENDIF.
      DATA(operand) = tokens[ idx ].
      DATA(args) = caller-source_target.
      args-start_line = first-row. args-end_line = stmt-trow.
      APPEND VALUE #( relation = relation caller_type = caller-object_type caller_name = caller-object_name
                      package_name = caller-package_name start_line = first-row end_line = stmt-trow
                      operand_line = operand-row operand_column = operand-col + 1 read_source_args = args ) TO hits.
    ENDLOOP.
    IF hits IS INITIAL. reason = 'NO_VERIFIED_STATIC_SITE'. ENDIF.
  ENDMETHOD.
ENDCLASS.

