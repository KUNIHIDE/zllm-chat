CLASS zcl_ai_dynpro_reader DEFINITION PUBLIC FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_flow_line,
             line_number TYPE i,
             text TYPE string,
           END OF ty_flow_line,
           BEGIN OF ty_element,
             name TYPE string,
             element_type TYPE string,
             container_name TYPE string,
             row TYPE i,
             column TYPE i,
           END OF ty_element,
           BEGIN OF ty_module,
             name TYPE string,
             phase TYPE string,
             flow_line TYPE i,
             program_name TYPE string,
             screen_number TYPE string,
             module_type TYPE string,
             binding TYPE string,
             physical_include TYPE string,
             physical_line TYPE i,
           END OF ty_module,
           BEGIN OF ty_subscreen,
             program_name TYPE string,
             screen_number TYPE string,
             phase TYPE string,
             flow_line TYPE i,
             area TYPE string,
             program_operand TYPE string,
             screen_operand TYPE string,
             target_program TYPE string,
             target_screen TYPE string,
             binding TYPE string,
           END OF ty_subscreen,
           BEGIN OF ty_location,
             name TYPE string,
             module_type TYPE string,
             physical_include TYPE string,
             physical_line TYPE i,
             read_source_args TYPE zcl_ai_repository=>ty_source_target,
           END OF ty_location,
           ty_locations TYPE STANDARD TABLE OF ty_location WITH EMPTY KEY,
           BEGIN OF ty_function,
             function_code TYPE string,
             function_text TYPE string,
             function_key TYPE string,
             function_key_label TYPE string,
           END OF ty_function,
           BEGIN OF ty_result,
             status TYPE string,
             message TYPE string,
             evidence_basis TYPE string,
             program_name TYPE string,
             package_name TYPE string,
             owner_type TYPE string,
             owner_name TYPE string,
             screen_number TYPE string,
             screen_type TYPE string,
             next_screen TYPE string,
             gui_status TYPE string,
             language TYPE string,
             page_start TYPE i,
             next_start_line TYPE i,
             total_elements TYPE i,
             total_functions TYPE i,
             total_flow_lines TYPE i,
             subscreens TYPE STANDARD TABLE OF ty_subscreen WITH EMPTY KEY,
             flow_logic TYPE STANDARD TABLE OF ty_flow_line WITH EMPTY KEY,
             elements TYPE STANDARD TABLE OF ty_element WITH EMPTY KEY,
             modules TYPE STANDARD TABLE OF ty_module WITH EMPTY KEY,
             module_locations TYPE ty_locations,
             status_locations TYPE ty_locations,
             function_codes TYPE STANDARD TABLE OF ty_function WITH EMPTY KEY,
             limited TYPE abap_bool,
             module_lookup_limited TYPE abap_bool,
             status_lookup_limited TYPE abap_bool,
           END OF ty_result.
    CLASS-METHODS read_screen IMPORTING program_name TYPE string package_name TYPE string OPTIONAL
                                       screen_number TYPE string max_results TYPE i DEFAULT 0 start_line TYPE i DEFAULT 0
                             RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS read_status IMPORTING program_name TYPE string package_name TYPE string OPTIONAL
                                       gui_status TYPE string language TYPE string OPTIONAL max_results TYPE i DEFAULT 0 start_line TYPE i DEFAULT 0
                             RETURNING VALUE(result) TYPE ty_result.

  PRIVATE SECTION.
    CONSTANTS gc_default_limit TYPE i VALUE 20.
    CONSTANTS gc_max_limit TYPE i VALUE 40.
    CLASS-METHODS resolve_host IMPORTING program_name TYPE string package_name TYPE string max_results TYPE i
                               RETURNING VALUE(result) TYPE ty_result.
    CLASS-METHODS locate_modules IMPORTING flow TYPE string_table limit TYPE i CHANGING result TYPE ty_result.
    CLASS-METHODS search_locations IMPORTING program TYPE string package TYPE string pattern TYPE string
                                             limit TYPE i modules TYPE abap_bool DEFAULT abap_false
                                   EXPORTING locations TYPE ty_locations incomplete TYPE abap_bool.
ENDCLASS.

CLASS zcl_ai_dynpro_reader IMPLEMENTATION.
  METHOD resolve_host.
    DATA(name) = to_upper( condense( program_name ) ).
    DATA(package) = to_upper( condense( package_name ) ).
    IF name IS INITIAL OR strlen( name ) > 40 OR name CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
      OR strlen( package ) > 30 OR package CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$'
      OR max_results < 0 OR max_results > gc_max_limit.
      result-status = 'INVALID_INPUT'.
      result-message = 'Use an exact program, an optional exact package and a limit from 1 to 40 or zero for the default.'.
      RETURN.
    ENDIF.
    DATA(info) = NEW zcl_ai_repository( )->get_object_info( VALUE #( object_type = 'PROG'
      object_name = name package_name = package ) ).
    IF info-status <> 'OK' OR lines( info-objects ) <> 1 OR info-objects[ 1 ]-source_status <> 'READABLE'.
      result-status = 'NOT_FOUND'. result-message = 'No visible active program in this scope.'. RETURN.
    ENDIF.
    DATA(host) = info-objects[ 1 ].
    IF host-object_name <> name OR ( package IS NOT INITIAL AND host-package_name <> package ).
      result-status = 'NOT_FOUND'. result-message = 'No matching visible host in this package.'. RETURN.
    ENDIF.
    result = VALUE #( status = 'OK' program_name = host-object_name package_name = host-package_name
                      owner_type = host-owner_type owner_name = host-owner_name ).
  ENDMETHOD.

  METHOD read_screen.
    IF start_line < 0.
      result-status = 'INVALID_INPUT'. result-message = 'Page starts at 1 or zero for the default.'. RETURN.
    ENDIF.
    IF strlen( screen_number ) <> 4 OR screen_number CN '0123456789'.
      result-status = 'INVALID_INPUT'. result-message = 'Use an exact four-digit screen number.'. RETURN.
    ENDIF.
    result = resolve_host( program_name = program_name package_name = package_name max_results = max_results ).
    CHECK result-status = 'OK'.
    DATA(limit) = COND i( WHEN max_results = 0 THEN gc_default_limit ELSE max_results ).
    DATA host TYPE progname.
    DATA screen TYPE d020s-dnum.
    DATA header TYPE rpy_dyhead.
    DATA containers TYPE dycatt_tab.
    DATA fields TYPE dyfatc_tab.
    DATA flow TYPE swydyflow.
    host = result-program_name.
    screen = screen_number.

    " 保留标准读接口内部的屏幕显示授权检查。
    CALL FUNCTION 'RPY_DYNPRO_READ'
      EXPORTING progname = host dynnr = screen
      IMPORTING header = header
      TABLES containers = containers fields_to_containers = fields flow_logic = flow
      EXCEPTIONS cancelled = 1 not_found = 2 permission_error = 3 error_message = 4 OTHERS = 4.
    CASE sy-subrc.
      WHEN 0.
      WHEN 2. result-status = 'NOT_FOUND'. result-message = 'No matching active screen.'. RETURN.
      WHEN 3. result-status = 'NO_AUTHORITY'. result-message = 'Screen display permission was denied.'. RETURN.
      WHEN OTHERS. result-status = 'SOURCE_UNAVAILABLE'. result-message = 'The screen definition could not be read.'. RETURN.
    ENDCASE.
    IF header-program <> host OR header-screen <> screen.
      result-status = 'SOURCE_UNAVAILABLE'. result-message = 'The screen read did not verify the requested identity.'. RETURN.
    ENDIF.
    result-evidence_basis = 'ACTIVE_DYNPRO'. result-screen_number = header-screen.
    result-screen_type = header-type. result-next_screen = header-nextscreen. result-language = header-language.
    " 相同游标分别取流逻辑和元素；流的行号与控件所在的行、列是不同坐标。
    result-total_flow_lines = lines( flow ).
    result-total_elements = lines( containers ) + lines( fields ).
    result-page_start = nmax( val1 = 1 val2 = start_line ).
    DATA(total) = nmax( val1 = result-total_flow_lines val2 = result-total_elements ).
    IF result-page_start > 1 AND result-page_start > total.
      result-status = 'PAGE_EXHAUSTED'. result-message = 'No more screen entries at this position.'. RETURN.
    ENDIF.
    DATA(last) = result-page_start + limit - 1.
    IF last < total. result-next_start_line = last + 1. result-limited = abap_true. ENDIF.

    DATA(first) = result-page_start.
    LOOP AT containers INTO DATA(container) FROM first TO last.
      APPEND VALUE #( name = container-name element_type = container-type container_name = container-element_of
                      row = container-line column = container-column ) TO result-elements.
    ENDLOOP.
    IF last > lines( containers ).
      DATA(field_first) = nmax( val1 = 1 val2 = first - lines( containers ) ).
      DATA(field_last) = last - lines( containers ).
      LOOP AT fields INTO DATA(field) FROM field_first TO field_last.
        APPEND VALUE #( name = field-name element_type = field-type container_name = field-cont_name
                        row = field-line column = field-column ) TO result-elements.
      ENDLOOP.
    ENDIF.
    CHECK first <= result-total_flow_lines.
    " 分页前先扫描完整流，保留跨页语句及当前 PROCESS 阶段；不自动读取被引用的子屏幕。
    DATA(flow_source) = VALUE string_table( ).
    LOOP AT flow INTO DATA(row).
      IF sy-tabix >= first AND sy-tabix <= last.
        APPEND VALUE #( line_number = sy-tabix text = row-line ) TO result-flow_logic.
      ENDIF.
      APPEND CONV string( row-line ) TO flow_source.
    ENDLOOP.
    locate_modules( EXPORTING flow = flow_source limit = limit CHANGING result = result ).
  ENDMETHOD.

  METHOD locate_modules.
    DATA tokens TYPE STANDARD TABLE OF stokes WITH EMPTY KEY.
    DATA statements TYPE STANDARD TABLE OF sstmnt WITH EMPTY KEY.
    SCAN ABAP-SOURCE flow TOKENS INTO tokens STATEMENTS INTO statements WITHOUT TRMAC.
    IF sy-subrc > 1. result-module_lookup_limited = abap_true. RETURN. ENDIF.
    DATA phase TYPE string.
    DATA(last) = result-page_start + limit - 1.
    DATA names TYPE SORTED TABLE OF string WITH UNIQUE KEY table_line.
    LOOP AT statements INTO DATA(statement).
      CHECK statement-from > 0 AND statement-from < statement-to AND statement-to <= lines( tokens ).
      DATA(first) = tokens[ statement-from ].
      IF first-row > last. EXIT. ENDIF.
      IF first-str = 'PROCESS'.
        CLEAR phase.
        DATA(second) = tokens[ statement-from + 1 ].
        IF second-str = 'BEFORE'.
          phase = 'PBO'.
        ELSEIF second-str = 'AFTER'.
          phase = 'PAI'.
        ELSEIF second-str = 'ON' AND statement-from + 2 <= statement-to.
          DATA(event) = tokens[ statement-from + 2 ].
          phase = COND #( WHEN event-str = 'HELP-REQUEST' THEN 'POH' WHEN event-str = 'VALUE-REQUEST' THEN 'POV' ).
        ENDIF.
        CONTINUE.
      ENDIF.
      IF first-str = 'CALL' AND tokens[ statement-from + 1 ]-str = 'SUBSCREEN'.
        CHECK first-row >= result-page_start AND statement-from + 2 <= statement-to.
        IF lines( result-subscreens ) >= limit.
          result-limited = abap_true. result-module_lookup_limited = abap_true. CONTINUE.
        ENDIF.
        DATA(sub) = VALUE ty_subscreen( program_name = result-program_name screen_number = result-screen_number
          phase = phase flow_line = first-row area = tokens[ statement-from + 2 ]-str binding = 'UNRESOLVED' ).
        IF statement-to = statement-from + 2.
          " PAI 仅指明区域。实际目标取决于本次 PBO 绑定，不从同名区域或其他页猜测。
          sub-binding = 'AREA_ONLY'.
        ELSEIF statement-to = statement-from + 5 AND tokens[ statement-from + 3 ]-str = 'INCLUDING'.
          sub-program_operand = tokens[ statement-from + 4 ]-str.
          sub-screen_operand = tokens[ statement-from + 5 ]-str.
          sub-binding = 'DYNAMIC'.
          DATA(program_literal) = sub-program_operand.
          DATA(screen_literal) = sub-screen_operand.
          REPLACE FIRST OCCURRENCE OF REGEX '^''([A-Za-z0-9_/$]{1,40})''$' IN program_literal WITH '$1'.
          IF sy-subrc = 0.
            REPLACE FIRST OCCURRENCE OF REGEX '^''([0-9]{4})''$' IN screen_literal WITH '$1'.
            IF strlen( screen_literal ) = 4 AND screen_literal CO '0123456789'.
              sub-target_program = program_literal.
              sub-target_screen = screen_literal.
              sub-binding = 'STATIC_LITERAL'.
            ENDIF.
          ENDIF.
        ENDIF.
        APPEND sub TO result-subscreens.
        CONTINUE.
      ENDIF.
      DATA(end_index) = statement-to - 1.
      LOOP AT tokens INTO DATA(token) FROM statement-from TO end_index WHERE str = 'MODULE'.
        CHECK token-row >= result-page_start AND token-row <= last.
        DATA(next_index) = sy-tabix + 1.
        DATA(module_name) = CONV string( tokens[ next_index ]-str ).
        CHECK module_name IS NOT INITIAL AND strlen( module_name ) <= 40
          AND module_name CO 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_'.
        IF lines( result-modules ) = limit.
          result-limited = abap_true. result-module_lookup_limited = abap_true. EXIT.
        ENDIF.
        APPEND VALUE #( name = module_name phase = phase flow_line = token-row
          program_name = result-program_name screen_number = result-screen_number
          module_type = COND #( WHEN phase = 'PBO' THEN 'OUTPUT'
                               WHEN phase = 'PAI' OR phase = 'POH' OR phase = 'POV' THEN 'INPUT' )
          binding = 'UNRESOLVED' ) TO result-modules.
        INSERT module_name INTO TABLE names.
      ENDLOOP.
    ENDLOOP.
    CHECK names IS NOT INITIAL.
    DATA alternatives TYPE string.
    CONCATENATE LINES OF names INTO alternatives SEPARATED BY '|'.
    DATA(pattern) = `^[[:space:]]*MODULE[[:space:]]+(` && alternatives && `)[[:space:]]+(INPUT|OUTPUT)[[:space:]]*[.]`.
    DATA source_limited TYPE abap_bool.
    " 相同模块名可同时有 INPUT、OUTPUT。内部为两者预留空间，仅返回本页实际需要的模块类型。
    DATA(search_limit) = 2 * limit.
    DATA locations TYPE ty_locations.
    search_locations( EXPORTING program = result-program_name package = result-package_name pattern = pattern limit = search_limit
                                modules = abap_true
                      IMPORTING locations = locations incomplete = source_limited ).
    LOOP AT locations INTO DATA(hit).
      CHECK line_exists( result-modules[ name = hit-name module_type = hit-module_type ] ).
      IF lines( result-module_locations ) >= limit. source_limited = abap_true. EXIT. ENDIF.
      APPEND hit TO result-module_locations.
    ENDLOOP.
    " 仅连接相同宿主下类型匹配且唯一的声明，覆盖不足时保留候选，不认定本次执行。
    IF source_limited = abap_true. result-module_lookup_limited = abap_true. ENDIF.
    LOOP AT result-modules ASSIGNING FIELD-SYMBOL(<module>).
      DATA(found) = 0.
      DATA site TYPE ty_location.
      CLEAR site.
      LOOP AT result-module_locations INTO DATA(candidate)
        WHERE name = <module>-name AND module_type = <module>-module_type.
        ADD 1 TO found.
        site = candidate.
      ENDLOOP.
      IF found = 1 AND site-physical_include IS NOT INITIAL AND site-physical_line > 0.
        " 同一宿主下仅见一个匹配声明时保留可回读位置。搜索未覆盖全树时只声明可见候选。
        <module>-binding = COND #( WHEN source_limited = abap_true THEN 'CANDIDATE_PARTIAL' ELSE 'STATIC_DECLARATION' ).
        <module>-physical_include = site-physical_include.
        <module>-physical_line = site-physical_line.
      ELSE.
        IF found > 1. <module>-binding = 'AMBIGUOUS'.
        ELSEIF source_limited = abap_true. <module>-binding = 'LOOKUP_PARTIAL'.
        ENDIF.
        result-module_lookup_limited = abap_true.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD search_locations.
    DATA(matches) = NEW zcl_ai_repository( )->search_code( iv_query = pattern iv_search_mode = 'REGEX'
      iv_main_program = program iv_package = package iv_max_results = limit + 1 iv_context_before = 0 iv_context_after = 0 ).
    incomplete = boolc( matches-success = abap_false OR matches-stop_reason <> 'COMPLETE' OR matches-truncated = abap_true ).
    LOOP AT matches-matches INTO DATA(match).
      DATA(normalized) = to_upper( match-source_line ).
      DATA location TYPE ty_location.
      CLEAR location.
      IF modules = abap_true.
        FIND REGEX pattern IN normalized SUBMATCHES location-name location-module_type.
        CHECK sy-subrc = 0.
      ELSE.
        " 跨程序引用和动态的状态设置不算作该程序的静态定位证据。
        SPLIT normalized AT '"' INTO normalized DATA(comment).
        IF condense( normalized ) CS 'OF PROGRAM'. CONTINUE. ENDIF.
        " 未在同一物理行结束时，下一行仍可能指定其他程序，不把它认作当前宿主的设置点。
        IF normalized NS '.'. incomplete = abap_true. CONTINUE. ENDIF.
      ENDIF.
      IF lines( locations ) = limit. incomplete = abap_true. EXIT. ENDIF.
      location-physical_include = match-include_name.
      IF location-physical_include IS INITIAL. location-physical_include = match-object_name. ENDIF.
      location-physical_line = match-line_number.
      location-read_source_args = VALUE #( object_type = match-object_type object_name = match-object_name
                                           start_line = match-line_number max_lines = 12 ).
      APPEND location TO locations.
    ENDLOOP.
  ENDMETHOD.

  METHOD read_status.
    IF start_line < 0.
      result-status = 'INVALID_INPUT'. result-message = 'Page starts at 1 or zero for the default.'. RETURN.
    ENDIF.
    DATA(status_text) = to_upper( condense( gui_status ) ).
    DATA status TYPE rsmpe_stat-code.
    status = status_text.
    IF status IS INITIAL OR status <> status_text OR status_text CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_/$-'.
      result-status = 'INVALID_INPUT'. result-message = 'Use an exact GUI status name.'. RETURN.
    ENDIF.
    DATA(language_text) = condense( language ).
    DATA language_key TYPE sylangu.
    CASE strlen( language_text ).
      WHEN 0. language_key = sy-langu.
      WHEN 1. SELECT SINGLE spras FROM t002 INTO language_key WHERE spras = language_text.
      WHEN 2.
        language_text = to_upper( language_text ).
        SELECT SINGLE spras FROM t002 INTO language_key WHERE laiso = language_text.
    ENDCASE.
    IF language_key IS INITIAL.
      result-status = 'INVALID_INPUT'. result-message = 'Use a recognized SAP or ISO language code.'. RETURN.
    ENDIF.
    result = resolve_host( program_name = program_name package_name = package_name max_results = max_results ).
    CHECK result-status = 'OK'.
    DATA(limit) = COND i( WHEN max_results = 0 THEN gc_default_limit ELSE max_results ).
    DATA host TYPE progname.
    host = result-program_name.
    DATA host_package TYPE devclass.
    DATA auth_group TYPE trdir-secu.
    host_package = result-package_name.
    SELECT SINGLE secu FROM trdir INTO auth_group WHERE name = host.
    IF sy-subrc <> 0.
      result-status = 'NOT_FOUND'. result-message = 'No visible active program in this scope.'. RETURN.
    ENDIF.
    " CUA 以程序为键保存。活动菜单读取前还需核对该程序的 GUI 状态显示权限。
    AUTHORITY-CHECK OBJECT 'S_DEVELOP' ID 'ACTVT' FIELD '03' ID 'DEVCLASS' FIELD host_package
      ID 'OBJTYPE' FIELD 'CUAD' ID 'OBJNAME' FIELD host ID 'P_GROUP' FIELD auth_group.
    IF sy-subrc <> 0.
      result-status = 'NO_AUTHORITY'. result-message = 'GUI status display permission could not be verified.'. RETURN.
    ENDIF.

    DATA statuses TYPE STANDARD TABLE OF rsmpe_stat WITH DEFAULT KEY.
    DATA texts TYPE STANDARD TABLE OF rsmpe_funt WITH DEFAULT KEY.
    DATA menus TYPE STANDARD TABLE OF rsmpe_men WITH DEFAULT KEY.
    DATA menu_texts TYPE STANDARD TABLE OF rsmpe_mnlt WITH DEFAULT KEY.
    DATA menu_bars TYPE STANDARD TABLE OF rsmpe_act WITH DEFAULT KEY.
    DATA buttons TYPE STANDARD TABLE OF rsmpe_but WITH DEFAULT KEY.
    DATA keys TYPE STANDARD TABLE OF rsmpe_pfk WITH DEFAULT KEY.
    DATA links TYPE STANDARD TABLE OF rsmpe_staf WITH DEFAULT KEY.
    DATA object_texts TYPE STANDARD TABLE OF rsmpe_atrt WITH DEFAULT KEY.
    DATA titles TYPE STANDARD TABLE OF rsmpe_titt WITH DEFAULT KEY.
    DATA fixed_buttons TYPE STANDARD TABLE OF rsmpe_buts WITH DEFAULT KEY.
    " 旧版函数内部会访问未用于投影的输出表，因此沿用完整表参数。
    CALL FUNCTION 'RS_CUA_INTERNAL_FETCH'
      EXPORTING program = host language = language_key state = 'A'
      TABLES sta = statuses fun = texts men = menus mtx = menu_texts act = menu_bars but = buttons
             pfk = keys set = links doc = object_texts tit = titles biv = fixed_buttons
      EXCEPTIONS not_found = 1 unknown_version = 2 error_message = 2 OTHERS = 2.
    IF sy-subrc <> 0.
      result-status = COND #( WHEN sy-subrc = 1 THEN 'NOT_FOUND' ELSE 'SOURCE_UNAVAILABLE' ).
      result-message = 'No readable active GUI definition was returned.'. RETURN.
    ENDIF.
    READ TABLE statuses INTO DATA(exact) WITH KEY code = status.
    IF sy-subrc <> 0.
      result-status = 'NOT_FOUND'. result-message = 'No matching active GUI status.'. RETURN.
    ENDIF.

    result-evidence_basis = 'ACTIVE_GUI_STATUS'. result-gui_status = status. result-language = language_key.
    result-page_start = nmax( val1 = 1 val2 = start_line ).
    " 按当前状态内的功能项顺序取页，不使用整张 CUA 关联表的下标。
    LOOP AT links INTO DATA(link) WHERE status = exact-code.
      ADD 1 TO result-total_functions.
      CHECK result-total_functions >= result-page_start AND lines( result-function_codes ) < limit.
      DATA(function) = VALUE ty_function( function_code = link-function ).
      READ TABLE keys INTO DATA(key) WITH KEY code = exact-pfkcode funcode = link-function.
      IF sy-subrc = 0.
        function-function_key = key-pfno.
        " 按 SAP Menu Painter 的标准退出键映射解释已核实的键位。
        function-function_key_label = SWITCH #( key-pfno
          WHEN '03' THEN 'F3'
          WHEN '12' THEN 'F12'
          WHEN '15' THEN 'Shift+F3' ).
        READ TABLE texts INTO DATA(text) WITH KEY code = link-function textno = key-funno.
        IF sy-subrc = 0. function-function_text = text-fun_text. ENDIF.
      ENDIF.
      APPEND function TO result-function_codes.
    ENDLOOP.

    IF result-page_start > 1 AND result-page_start > result-total_functions.
      result-status = 'PAGE_EXHAUSTED'. result-message = 'No more GUI functions at this position.'. RETURN.
    ENDIF.
    IF result-page_start + limit <= result-total_functions.
      result-limited = abap_true. result-next_start_line = result-page_start + limit.
    ENDIF.
    DATA(pattern) = `^[[:space:]]*SET[[:space:]]+PF-STATUS[[:space:]]+`
      && '''' && status_text && '''([[:space:]]|[.])'.
    search_locations( EXPORTING program = result-program_name package = result-package_name pattern = pattern limit = limit
                      IMPORTING locations = result-status_locations incomplete = result-status_lookup_limited ).
  ENDMETHOD.
ENDCLASS.
