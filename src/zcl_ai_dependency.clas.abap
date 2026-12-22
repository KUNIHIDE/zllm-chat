CLASS zcl_ai_dependency DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_input,
             object_type TYPE string, object_name TYPE string, package_name TYPE string, max_results TYPE i,
           END OF ty_input,
           BEGIN OF ty_site,
             physical_include TYPE string, scope_name TYPE string, start_line TYPE i, end_line TYPE i,
             operand_line TYPE i, operand_column TYPE i, read_source_args TYPE zcl_ai_repository=>ty_source_target,
           END OF ty_site,
           ty_sites TYPE STANDARD TABLE OF ty_site WITH EMPTY KEY,
           BEGIN OF ty_dependency,
             object_type TYPE string, object_name TYPE string, package_name TYPE string,
             owner_type TYPE string, owner_name TYPE string, relation TYPE string,
             evidence_basis TYPE string, site_count TYPE i, sites TYPE ty_sites,
           END OF ty_dependency,
           ty_dependencies TYPE STANDARD TABLE OF ty_dependency WITH EMPTY KEY,
           BEGIN OF ty_issue, reason TYPE string, count TYPE i, END OF ty_issue,
           ty_issues TYPE STANDARD TABLE OF ty_issue WITH EMPTY KEY,
           BEGIN OF ty_coverage,
             complete TYPE abap_bool, results_truncated TYPE abap_bool, samples_truncated TYPE abap_bool,
             scanned_units TYPE i, scanned_lines TYPE i, total_dependencies TYPE i,
             test_ranges_excluded TYPE i, package_boundaries TYPE i, stop_reason TYPE string, issues TYPE ty_issues,
           END OF ty_coverage,
           BEGIN OF ty_result,
             status TYPE string, message TYPE string, root TYPE zcl_ai_repository=>ty_object_info,
             dependencies TYPE ty_dependencies, coverage TYPE ty_coverage,
           END OF ty_result.
    METHODS analyze_dependency IMPORTING input TYPE ty_input RETURNING VALUE(result) TYPE ty_result.
  PRIVATE SECTION.
    TYPES: BEGIN OF ty_key,
             kind TYPE string, name TYPE string, relation TYPE string, physical TYPE string, row TYPE i, col TYPE i,
           END OF ty_key,
           BEGIN OF ty_lookup,
             kind TYPE string, name TYPE string, info TYPE zcl_ai_repository=>ty_object_info,
           END OF ty_lookup.
    DATA repo TYPE REF TO zcl_ai_repository.
    DATA scanner TYPE REF TO zcl_ai_call_hierarchy.
    DATA output TYPE ty_result.
    DATA source_package TYPE string.
    DATA master TYPE progname.
    DATA queue TYPE STANDARD TABLE OF zcl_ai_repository=>ty_object_info WITH EMPTY KEY.
    DATA queued TYPE HASHED TABLE OF progname WITH UNIQUE KEY table_line.
    DATA groups TYPE SORTED TABLE OF ty_dependency WITH UNIQUE KEY object_type object_name relation.
    DATA positions TYPE HASHED TABLE OF ty_key WITH UNIQUE KEY kind name relation physical row col.
    DATA resolved TYPE HASHED TABLE OF ty_lookup WITH UNIQUE KEY kind name.
    DATA guarded TYPE abap_bool.
    METHODS issue IMPORTING reason TYPE string amount TYPE i DEFAULT 1.
    METHODS enqueue IMPORTING info TYPE zcl_ai_repository=>ty_object_info.
    METHODS class_sources.
    METHODS class_relations.
    METHODS declaration IMPORTING kind TYPE string name TYPE seoclsname relation TYPE string.
    METHODS lookup IMPORTING kind TYPE string name TYPE string RETURNING VALUE(info) TYPE zcl_ai_repository=>ty_object_info.
    METHODS dictionary IMPORTING kind TYPE string name TYPE string RETURNING VALUE(info) TYPE zcl_ai_repository=>ty_object_info.
    METHODS process_unit IMPORTING info TYPE zcl_ai_repository=>ty_object_info.
    METHODS statement_refs IMPORTING doc TYPE zcl_ai_call_hierarchy=>ty_unit
                                     info TYPE zcl_ai_repository=>ty_object_info stmt TYPE sstmnt.
    METHODS add_operand IMPORTING doc TYPE zcl_ai_call_hierarchy=>ty_unit caller TYPE zcl_ai_repository=>ty_object_info
                                  stmt TYPE sstmnt token TYPE stokes relation TYPE string target TYPE zcl_ai_repository=>ty_object_info.
    METHODS record IMPORTING target TYPE zcl_ai_repository=>ty_object_info relation TYPE string site TYPE ty_site OPTIONAL.
ENDCLASS.

CLASS zcl_ai_dependency IMPLEMENTATION.
  METHOD analyze_dependency.
    CLEAR: output, queue, queued, groups, positions, resolved, guarded.
    repo = NEW #( ). scanner = NEW #( ).
    DATA(kind) = to_upper( condense( input-object_type ) ).
    DATA(limit) = input-max_results.
    source_package = to_upper( condense( input-package_name ) ).
    output-status = 'INVALID_INPUT'.
    IF limit < 0 OR limit > 100 OR strlen( source_package ) > 30 OR source_package CA '*+?% '.
      output-message = 'Use an exact source package and max_results 1..100 (0 = 30).'.
      result = output. RETURN.
    ENDIF.
    IF limit = 0. limit = 30. ENDIF.
    IF kind <> 'PROG' AND kind <> 'CLAS'.
      output-status = 'UNSUPPORTED'. output-message = 'Use PROG (executable report) or CLAS.'.
      result = output. RETURN.
    ENDIF.
    DATA(identity) = repo->get_object_info( VALUE #( object_type = kind object_name = input-object_name package_name = source_package ) ).
    output-status = identity-status. output-message = identity-message.
    IF identity-status <> 'OK'. result = output. RETURN. ENDIF.
    output-root = identity-objects[ 1 ].
    IF kind = 'PROG'.
      DATA subc TYPE trdir-subc.
      SELECT SINGLE subc INTO subc FROM trdir WHERE name = output-root-object_name.
      IF sy-subrc <> 0 OR subc <> '1'.
        output-status = 'UNSUPPORTED'. output-message = 'Only executable reports are supported as PROG roots.'.
        result = output. RETURN.
      ENDIF.
      master = output-root-object_name. enqueue( output-root ).
    ELSE.
      master = cl_oo_classname_service=>get_classpool_name( CONV #( output-root-object_name ) ).
      class_sources( ). class_relations( ).
    ENDIF.
    " 编译单元的 Include 可嵌套；只展开源码组成关系，永远不展开被调对象。
    DATA idx TYPE i.
    WHILE idx < lines( queue ) AND guarded IS INITIAL.
      ADD 1 TO idx. process_unit( queue[ idx ] ).
    ENDWHILE.
    output-coverage-total_dependencies = lines( groups ).
    IF lines( groups ) <= limit.
      APPEND LINES OF groups TO output-dependencies.
    ELSE.
      " 只在超限时轮流取各类关系，避免排在前面的类成员挤掉表读取等关系。
      " 保留各类内部的对象顺序，较小上限得到相同前缀。
      TYPES: BEGIN OF ty_bucket, kind TYPE string, rel TYPE string, hits TYPE i, END OF ty_bucket,
             BEGIN OF ty_pick, rank TYPE i, pos TYPE i, END OF ty_pick.
      DATA buckets TYPE HASHED TABLE OF ty_bucket WITH UNIQUE KEY kind rel.
      DATA picks TYPE STANDARD TABLE OF ty_pick WITH EMPTY KEY.
      LOOP AT groups ASSIGNING FIELD-SYMBOL(<dep>).
        DATA(pos) = sy-tabix.
        READ TABLE buckets ASSIGNING FIELD-SYMBOL(<bucket>) WITH TABLE KEY kind = <dep>-object_type rel = <dep>-relation.
        IF sy-subrc <> 0.
          INSERT VALUE #( kind = <dep>-object_type rel = <dep>-relation ) INTO TABLE buckets ASSIGNING <bucket>.
        ENDIF.
        ADD 1 TO <bucket>-hits.
        APPEND VALUE #( rank = <bucket>-hits pos = pos ) TO picks.
      ENDLOOP.
      SORT picks BY rank pos.
      LOOP AT picks INTO DATA(pick) TO limit.
        APPEND groups[ pick-pos ] TO output-dependencies.
      ENDLOOP.
      output-coverage-results_truncated = abap_true.
    ENDIF.
    IF output-coverage-issues IS INITIAL.
      output-coverage-complete = abap_true. output-coverage-stop_reason = 'REQUESTED_SCOPE_EXHAUSTED'.
    ELSE.
      output-coverage-stop_reason = 'PARTIAL'.
    ENDIF.
    output-message = 'Direct dependencies of the visible active sources. Counts refer to verified sites.'.
    IF output-coverage-results_truncated = abap_true.
      output-message = output-message && ' Display sampled across target types and relations.'.
    ENDIF.
    result = output.
  ENDMETHOD.

  METHOD issue.
    CHECK reason IS NOT INITIAL.
    READ TABLE output-coverage-issues ASSIGNING FIELD-SYMBOL(<issue>) WITH KEY reason = reason.
    IF sy-subrc = 0. ADD amount TO <issue>-count.
    ELSE. APPEND VALUE #( reason = reason count = amount ) TO output-coverage-issues. ENDIF.
  ENDMETHOD.

  METHOD enqueue.
    CHECK info-object_name IS NOT INITIAL.
    DATA(physical) = CONV progname( info-object_name ).
    CHECK NOT line_exists( queued[ table_line = physical ] ).
    IF source_package IS NOT INITIAL AND info-package_name <> source_package.
      ADD 1 TO output-coverage-package_boundaries. RETURN.
    ENDIF.
    IF lines( queue ) >= 64. issue( 'SOURCE_UNIT_LIMIT' ). RETURN. ENDIF.
    INSERT physical INTO TABLE queued. APPEND info TO queue.
  ENDMETHOD.

  METHOD class_sources.
    DATA: cls TYPE seoclsname, includes TYPE seoincl_t.
    cls = output-root-object_name.
    cl_oo_classname_service=>get_all_class_includes( EXPORTING class_name = cls RECEIVING result = includes EXCEPTIONS OTHERS = 1 ).
    IF sy-subrc <> 0. issue( 'CLASS_SOURCE_LIST_UNAVAILABLE' ). RETURN. ENDIF.
    SORT includes. DELETE ADJACENT DUPLICATES FROM includes.
    LOOP AT includes INTO DATA(inc).
      " 标准服务既会给出汇总源，也会给出可回读的物理成员。按成员角色选取以免重复。
      DATA(suffix) = CONV string( inc+30 ).
      CASE suffix.
        WHEN 'CCAU'. ADD 1 TO output-coverage-test_ranges_excluded. CONTINUE.
        WHEN 'CU' OR 'CO' OR 'CI' OR 'CCDEF' OR 'CCIMP' OR 'CCMAC'.
        WHEN OTHERS.
          CHECK suffix CP 'CM*'.
      ENDCASE.
      DATA(name) = CONV string( inc ).
      DATA(info) = lookup( kind = 'INCL' name = name ).
      IF info IS INITIAL.
        " 类服务也可列出未生成的可选空段；若存在活动物理源码却不可读，报告覆盖缺口。
        DATA active TYPE reposrc-r3state.
        SELECT SINGLE r3state INTO active FROM reposrc WHERE progname = inc AND r3state = 'A'.
        IF sy-subrc = 0. issue( 'SOURCE_UNAVAILABLE' ). ENDIF.
        CONTINUE.
      ENDIF.
      IF info-owner_type = 'CLAS' AND info-owner_name = cls. enqueue( info ).
      ELSE. issue( 'CLASS_SOURCE_OWNER_UNRESOLVED' ). ENDIF.
    ENDLOOP.
    IF queue IS INITIAL. issue( 'CLASS_SOURCE_LIST_EMPTY' ). ENDIF.
  ENDMETHOD.

  METHOD class_relations.
    DATA: superclass TYPE seoclsname, interfaces TYPE STANDARD TABLE OF seoclsname WITH EMPTY KEY.
    SELECT SINGLE refclsname INTO superclass FROM vseoextend WHERE clsname = output-root-object_name AND version = '1'.
    IF sy-subrc = 0. declaration( kind = 'CLAS' name = superclass relation = 'INHERITANCE' ). ENDIF.
    SELECT DISTINCT refclsname INTO TABLE interfaces FROM vseoimplem UP TO 257 ROWS
      WHERE clsname = output-root-object_name AND version = '1' ORDER BY refclsname.
    IF lines( interfaces ) > 256. DELETE interfaces INDEX 257. issue( 'INTERFACE_LIMIT' ). ENDIF.
    LOOP AT interfaces INTO DATA(iface).
      declaration( kind = 'INTF' name = iface relation = 'INTERFACE_IMPLEMENTATION' ).
    ENDLOOP.
  ENDMETHOD.

  METHOD declaration.
    DATA(info) = lookup( kind = kind name = CONV #( name ) ).
    IF info IS INITIAL. issue( 'TARGET_UNAVAILABLE' ). RETURN. ENDIF.
    record( target = info relation = relation ).
  ENDMETHOD.

  METHOD lookup.
    READ TABLE resolved ASSIGNING FIELD-SYMBOL(<cached>) WITH TABLE KEY kind = kind name = name.
    IF sy-subrc = 0. info = <cached>-info. RETURN. ENDIF.
    IF lines( resolved ) >= 1024. issue( 'OBJECT_LOOKUP_LIMIT' ). RETURN. ENDIF.
    IF kind = 'SQL' OR kind = 'DDIC'.
      info = dictionary( kind = kind name = name ).
    ELSE.
      DATA(r) = repo->get_object_info( VALUE #( object_type = kind object_name = name ) ).
      IF r-status = 'OK'. info = r-objects[ 1 ]. ENDIF.
    ENDIF.
    INSERT VALUE #( kind = kind name = name info = info ) INTO TABLE resolved.
  ENDMETHOD.

  METHOD dictionary.
    DATA: tabclass TYPE dd02l-tabclass, roll TYPE dd04l-rollname, objtype TYPE tadir-object, pkg TYPE tadir-devclass,
          directory_name TYPE tadir-obj_name.
    CHECK name IS NOT INITIAL AND strlen( name ) <= 30 AND name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ_0123456789/'.
    SELECT SINGLE tabclass INTO tabclass FROM dd02l WHERE tabname = name AND as4local = 'A'.
    CASE tabclass.
      WHEN 'TRANSP' OR 'POOL' OR 'CLUSTER'. objtype = 'TABL'.
      WHEN 'INTTAB' OR 'APPEND'. CHECK kind = 'DDIC'. objtype = 'TABL'.
      WHEN OTHERS.
        CHECK kind = 'DDIC'.
        SELECT SINGLE rollname INTO roll FROM dd04l WHERE rollname = name AND as4local = 'A'.
        CHECK sy-subrc = 0. objtype = 'DTEL'.
    ENDCASE.
    SELECT SINGLE devclass INTO pkg FROM tadir
      WHERE pgmid = 'R3TR' AND object = objtype AND obj_name = name AND delflag = space.
    CHECK sy-subrc = 0 AND pkg IS NOT INITIAL.
    " 和 READ_DDIC 一致，使用目标实际包和实际对象名检查显示权限。此处只需要对象身份。
    directory_name = name.
    AUTHORITY-CHECK OBJECT 'S_DEVELOP' ID 'ACTVT' FIELD '03' ID 'DEVCLASS' FIELD pkg
      ID 'OBJTYPE' FIELD objtype ID 'OBJNAME' FIELD directory_name ID 'P_GROUP' DUMMY.
    CHECK sy-subrc = 0.
    info-object_type = objtype. info-object_name = name. info-package_name = pkg.
    info-owner_type = objtype. info-owner_name = name.
  ENDMETHOD.

  METHOD process_unit.
    DATA(physical) = CONV progname( info-object_name ).
    DATA(doc) = scanner->scan_unit( physical = physical kind = info-object_type master = master package_name = source_package ).
    LOOP AT doc-issues INTO DATA(problem). issue( reason = problem-reason amount = problem-count ). ENDLOOP.
    IF doc-source IS NOT INITIAL OR doc-issues IS INITIAL. ADD 1 TO output-coverage-scanned_units. ENDIF.
    output-coverage-scanned_lines = output-coverage-scanned_lines + lines( doc-source ).
    output-coverage-test_ranges_excluded = output-coverage-test_ranges_excluded + lines( doc-test_ranges ).
    LOOP AT doc-sites INTO DATA(found).
      DATA(site) = VALUE ty_site( physical_include = found-hit-caller_name scope_name = found-scope_name
        start_line = found-hit-start_line end_line = found-hit-end_line operand_line = found-hit-operand_line
        operand_column = found-hit-operand_column read_source_args = found-hit-read_source_args ).
      record( target = found-target relation = found-hit-relation site = site ).
      IF guarded = abap_true. RETURN. ENDIF.
    ENDLOOP.
    " 共享扫描器给出完整语句范围。宏体中即使出现形似 INCLUDE / SELECT 的文本也不计数。
    DATA(excluded_ranges) = doc-test_ranges.
    APPEND LINES OF doc-macro_ranges TO excluded_ranges.
    LOOP AT doc-statements INTO DATA(stmt).
      CHECK stmt-from > 0 AND stmt-to >= stmt-from AND stmt-to <= lines( doc-tokens ).
      DATA(first) = doc-tokens[ stmt-from ].
      DATA(excluded) = abap_false.
      LOOP AT excluded_ranges INTO DATA(rng) WHERE first <= first-row AND last >= first-row.
        IF first-row = rng-first AND first-col < rng-col_from. CONTINUE. ENDIF.
        IF first-row = rng-last AND first-col > rng-col_to. CONTINUE. ENDIF.
        excluded = abap_true. EXIT.
      ENDLOOP.
      CHECK excluded IS INITIAL.
      statement_refs( doc = doc info = info stmt = stmt ).
      IF guarded = abap_true. RETURN. ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD statement_refs.
    DATA(first) = doc-tokens[ stmt-from ].
    DATA(cursor) = stmt-from + 1.
    CHECK cursor <= stmt-to.
    DATA(operand) = doc-tokens[ cursor ].
    IF first-str = 'INCLUDE' AND operand-str <> 'TYPE' AND operand-str <> 'STRUCTURE'.
      DATA(child) = lookup( kind = 'INCL' name = operand-str ).
      IF child IS INITIAL. issue( 'INCLUDE_UNAVAILABLE' ). RETURN. ENDIF.
      add_operand( doc = doc caller = info stmt = stmt token = operand relation = 'INCLUDE' target = child ).
      enqueue( child ). RETURN.
    ENDIF.
    LOOP AT doc-tokens INTO DATA(keyword) FROM stmt-from TO stmt-to.
      cursor = sy-tabix + 1. CHECK cursor <= stmt-to.
      operand = doc-tokens[ cursor ].
      DATA: relation TYPE string, name TYPE string, target TYPE zcl_ai_repository=>ty_object_info.
      CLEAR: target, relation, name.
      IF first-str = 'SELECT' AND ( keyword-str = 'FROM' OR keyword-str = 'JOIN' ).
        IF operand-str CP '(*'. issue( 'DYNAMIC_SQL_SOURCE' ). CONTINUE. ENDIF.
        name = operand-str.
        IF name CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/'. issue( 'SQL_SOURCE_UNRESOLVED' ). CONTINUE. ENDIF.
        target = lookup( kind = 'SQL' name = name ).
        IF target IS INITIAL. issue( 'SQL_SOURCE_UNRESOLVED' ). CONTINUE. ENDIF.
        relation = 'SQL_READ'.
      ELSEIF keyword-str = 'TYPE' OR keyword-str = 'STRUCTURE' AND first-str = 'INCLUDE'.
        " 跳过形态限定词，保留最终操作数的物理位置；如 TYPE STANDARD TABLE OF bapi...。
        WHILE cursor <= stmt-to.
          operand = doc-tokens[ cursor ].
          CASE operand-str.
            WHEN 'STANDARD' OR 'SORTED' OR 'HASHED' OR 'TABLE' OR 'OF' OR 'RANGE' OR 'LINE' OR 'REF' OR 'TO'.
              ADD 1 TO cursor.
            WHEN OTHERS. EXIT.
          ENDCASE.
        ENDWHILE.
        CHECK cursor <= stmt-to.
        SPLIT operand-str AT '-' INTO name DATA(component).
        CHECK name IS NOT INITIAL AND strlen( name ) <= 30 AND name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/'.
        target = lookup( kind = 'DDIC' name = name ).
        CHECK target IS NOT INITIAL.
        " 同名本地 TYPES 优先于 DDIC。只有编译器能把此处映射到全局名时才发布类型边。
        DATA(bound) = scanner->bound_type( physical = CONV #( info-object_name ) row = operand-row col = operand-col + 1 ).
        IF bound IS INITIAL. issue( 'TYPE_BINDING_UNAVAILABLE' ). CONTINUE. ENDIF.
        DATA(global_name) = '\TY:' && name.
        CHECK bound = global_name OR bound CP global_name && '\*'.
        relation = 'TYPE_REFERENCE'.
      ELSE.
        CONTINUE.
      ENDIF.
      add_operand( doc = doc caller = info stmt = stmt token = operand relation = relation target = target ).
    ENDLOOP.
  ENDMETHOD.

  METHOD add_operand.
    DATA(site) = VALUE ty_site( physical_include = caller-object_name start_line = doc-tokens[ stmt-from ]-row
      end_line = stmt-trow operand_line = token-row operand_column = token-col + 1 read_source_args = caller-source_target ).
    LOOP AT doc-scopes INTO DATA(block) WHERE first <= token-row AND last >= token-row.
      IF token-row = block-first AND token-col < block-col_from OR token-row = block-last AND token-col > block-col_to. CONTINUE. ENDIF.
      site-scope_name = block-name. EXIT.
    ENDLOOP.
    IF site-scope_name IS INITIAL. site-scope_name = caller-object_name. ENDIF.
    site-read_source_args-start_line = site-start_line. site-read_source_args-end_line = site-end_line.
    record( target = target relation = relation site = site ).
  ENDMETHOD.

  METHOD record.
    CHECK target-object_name IS NOT INITIAL.
    IF target-object_type = output-root-object_type AND target-object_name = output-root-object_name. RETURN. ENDIF.
    IF target-object_type = 'METH' AND target-owner_type = 'CLAS' AND target-owner_name = output-root-object_name
       AND output-root-object_type = 'CLAS'. RETURN. ENDIF.
    IF site IS SUPPLIED.
      DATA(key) = VALUE ty_key( kind = target-object_type name = target-object_name relation = relation
        physical = site-physical_include row = site-operand_line col = site-operand_column ).
      IF line_exists( positions[ kind = key-kind name = key-name relation = relation
        physical = key-physical row = key-row col = key-col ] ). RETURN. ENDIF.
      IF lines( positions ) >= 12000. issue( 'SITE_BUDGET' ). guarded = abap_true. RETURN. ENDIF.
      INSERT key INTO TABLE positions.
    ENDIF.
    READ TABLE groups ASSIGNING FIELD-SYMBOL(<group>) WITH TABLE KEY object_type = target-object_type
      object_name = target-object_name relation = relation.
    IF sy-subrc <> 0.
      INSERT VALUE #( object_type = target-object_type object_name = target-object_name package_name = target-package_name
        owner_type = target-owner_type owner_name = target-owner_name relation = relation )
        INTO TABLE groups ASSIGNING <group>.
    ENDIF.
    IF site IS NOT SUPPLIED. <group>-evidence_basis = 'ACTIVE_METADATA'. RETURN. ENDIF.
    IF <group>-evidence_basis = 'ACTIVE_METADATA' OR <group>-evidence_basis = 'ACTIVE_METADATA_AND_SOURCE'.
      <group>-evidence_basis = 'ACTIVE_METADATA_AND_SOURCE'.
    ELSE. <group>-evidence_basis = 'ACTIVE_SOURCE'. ENDIF.
    ADD 1 TO <group>-site_count.
    IF lines( <group>-sites ) < 3. APPEND site TO <group>-sites.
    ELSE. output-coverage-samples_truncated = abap_true. ENDIF.
  ENDMETHOD.
ENDCLASS.
