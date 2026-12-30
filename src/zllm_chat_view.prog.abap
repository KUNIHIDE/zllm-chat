" ZLLM_CHAT 的本地视图：根据一次刷新所需的数据生成 HTML。
" SAP GUI 控件、模型客户端和工具执行都由调用方管理。
CLASS lcl_chat_view DEFINITION FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_session_entry,
             conv_id TYPE sysuuid_c32,
             updated_at TYPE timestampl,
             title TYPE c LENGTH 100,
             revision TYPE i,
             pinned TYPE abap_bool,
           END OF ty_session_entry,
           ty_session_entries TYPE STANDARD TABLE OF ty_session_entry WITH EMPTY KEY,
           BEGIN OF ty_skill_entry,
             skill_id TYPE string,
             scope TYPE c LENGTH 1,
             owner TYPE syuname,
             deploy_mode TYPE c LENGTH 1,
             name TYPE string,
             description TYPE string,
             allowed_tools TYPE string_table,
             first_tool TYPE string,
             enabled TYPE abap_bool,
             etag TYPE sysuuid_c32,
           END OF ty_skill_entry,
           ty_skill_entries TYPE STANDARD TABLE OF ty_skill_entry WITH EMPTY KEY,
           BEGIN OF ty_skill_panel,
             mode TYPE string,
             can_manage TYPE abap_bool,
             inherits TYPE abap_bool,
             entries TYPE ty_skill_entries,
             inherited TYPE ty_skill_entries,
             scope TYPE c LENGTH 1,
             owner TYPE syuname,
             keyword TYPE string,
             state TYPE string,
             after_id TYPE string,
             next_id TYPE string,
             editor TYPE string,
             publish_source TYPE ty_skill_entry,
             publish_target TYPE ty_skill_entry,
             publish_token TYPE sysuuid_c32,
             selection TYPE lcl_chat_skill_runtime=>ty_refs,
             muted_deployments TYPE lcl_chat_skill_runtime=>ty_refs,
             list_error TYPE string,
             preview TYPE ty_skill_entry,
             preview_markdown TYPE string,
             preview_token TYPE sysuuid_c32,
           END OF ty_skill_panel,
           BEGIN OF ty_history_options,
             page TYPE i,
             draft_action TYPE string,
             draft_prompt TYPE string,
             draft_program TYPE string,
             attachments TYPE lcl_chat_vision=>ty_file_labels,
             image_recognized TYPE abap_bool,
             sessions TYPE ty_session_entries,
             session_id TYPE sysuuid_c32,
             session_list_ok TYPE abap_bool,
             save_failed TYPE abap_bool,
             skills TYPE ty_skill_panel,
             reuse_open TYPE abap_bool,
             reuse_dialog TYPE abap_bool,
             reuse_feedback TYPE string,
             reuse_draft TYPE zcl_ai_reuse_requests=>ty_draft,
             reuse_requests TYPE zcl_ai_reuse_requests=>ty_requests,
             reuse_detail TYPE zai_reuse_req,
             reuse_delivery TYPE zcl_ai_reuse_requests=>ty_delivery,
             reuse_legacy_zip TYPE abap_bool,
             reuse_reviewer TYPE abap_bool,
             reuse_approvals TYPE zcl_ai_reuse_requests=>ty_approvals,
             reuse_candidates TYPE zcl_ai_tool_catalog=>ty_managed_list,
             view_token TYPE sysuuid_c32,
             send_ticket TYPE sysuuid_c32,
             busy TYPE abap_bool,
             paused TYPE abap_bool,
             retry_available TYPE abap_bool,
             font_scale TYPE i,
             deep_mode TYPE abap_bool,
             show_live_run TYPE abap_bool,
             live_run TYPE zcl_ai_chat_async_pipe=>ty_run_log,
             run_logs TYPE zcl_ai_chat_async_pipe=>ty_run_logs,
             files TYPE zcl_ai_chat_files=>ty_cards,
           END OF ty_history_options,
           BEGIN OF ty_history_range,
             page TYPE i,
             last_page TYPE i,
             first TYPE i,
             last TYPE i,
           END OF ty_history_range.
    CLASS-METHODS build_page
      IMPORTING it_messages   TYPE zllm_msgs
                iv_session_no TYPE i
                iv_status     TYPE string
                iv_registered_tools TYPE string OPTIONAL
                is_history TYPE ty_history_options OPTIONAL
      RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS history_range
      IMPORTING it_messages TYPE zllm_msgs iv_page TYPE i
      RETURNING VALUE(rs_range) TYPE ty_history_range.
    CLASS-METHODS build_update
      IMPORTING it_messages TYPE zllm_msgs iv_session_no TYPE i iv_status TYPE string
                iv_registered_tools TYPE string is_history TYPE ty_history_options iv_patch TYPE string iv_revision TYPE i
      RETURNING VALUE(rv_html) TYPE string.

  PRIVATE SECTION.
    CONSTANTS gc_questions_per_page TYPE i VALUE 10.
    CONSTANTS gc_sessions_per_list TYPE i VALUE 20.
    CONSTANTS gc_pinned_per_list TYPE i VALUE 10.
    CLASS-METHODS styles RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS client_script RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS composer_script RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS live_script RETURNING VALUE(rv_html) TYPE string.
    TYPES ty_font_steps TYPE STANDARD TABLE OF i WITH EMPTY KEY.
    CLASS-METHODS font_steps RETURNING VALUE(rt_steps) TYPE ty_font_steps.
    CLASS-METHODS font_styles IMPORTING iv_styles TYPE string RETURNING VALUE(rv_css) TYPE string.
    CLASS-METHODS font_script RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS reply_markdown_script RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS evidence_answer IMPORTING content TYPE string RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS reply_inline_script RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS reply_table_script RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS page_header IMPORTING iv_font_scale TYPE i iv_deep_mode TYPE abap_bool
      RETURNING VALUE(rv_html) TYPE string.

    CLASS-METHODS navigation
      IMPORTING is_history TYPE ty_history_options
      RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS session_navigation
      IMPORTING is_history TYPE ty_history_options
      RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS session_time
      IMPORTING iv_stamp TYPE timestampl
      RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS skill_content IMPORTING is_panel TYPE ty_skill_panel RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS reuse_content IMPORTING history TYPE ty_history_options RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS reuse_detail IMPORTING history TYPE ty_history_options RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS reuse_review IMPORTING history TYPE ty_history_options RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS skill_admin IMPORTING is_panel TYPE ty_skill_panel RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS skill_filters IMPORTING is_panel TYPE ty_skill_panel RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS skill_pages IMPORTING is_panel TYPE ty_skill_panel RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS skill_deploy_label IMPORTING iv_mode TYPE clike RETURNING VALUE(rv_label) TYPE string.
    CLASS-METHODS skill_selection IMPORTING is_panel TYPE ty_skill_panel RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS applied_skill_count IMPORTING is_panel TYPE ty_skill_panel RETURNING VALUE(count) TYPE i.
    CLASS-METHODS skill_tools IMPORTING is_entry TYPE ty_skill_entry
      RETURNING VALUE(rv_html) TYPE string.

    CLASS-METHODS history
      IMPORTING it_messages TYPE zllm_msgs is_range TYPE ty_history_range
        it_run_logs TYPE zcl_ai_chat_async_pipe=>ty_run_logs
        it_files TYPE zcl_ai_chat_files=>ty_cards
      RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS file_links IMPORTING it_files TYPE zcl_ai_chat_files=>ty_cards iv_question TYPE i
      RETURNING VALUE(html) TYPE string.
    CLASS-METHODS execution_panel IMPORTING is_run TYPE zcl_ai_chat_async_pipe=>ty_run_log
        iv_live TYPE abap_bool DEFAULT abap_false iv_status TYPE string OPTIONAL
      RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS history_navigation
      IMPORTING is_range TYPE ty_history_range
      RETURNING VALUE(rv_html) TYPE string.

    CLASS-METHODS tool_chain
      IMPORTING it_rounds TYPE string_table
                iv_requests TYPE i
                iv_detail_key TYPE string
      RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS tool_round
      IMPORTING is_message TYPE zllm_msg iv_round TYPE i
      RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS table_data_result
      IMPORTING iv_content TYPE string
      RETURNING VALUE(rv_html) TYPE string.

    CLASS-METHODS input_area
      IMPORTING iv_status_html TYPE string
                is_history TYPE ty_history_options
      RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS attachment IMPORTING is_history TYPE ty_history_options RETURNING VALUE(rv_html) TYPE string.
    CLASS-METHODS encode_patch IMPORTING iv_value TYPE string RETURNING VALUE(rv_base64) TYPE string.

    CLASS-METHODS context_panel
      IMPORTING iv_session_no  TYPE i
                iv_count       TYPE i
                iv_status_html TYPE string
                iv_registered_tools TYPE string
      RETURNING VALUE(rv_html) TYPE string.

    CLASS-METHODS escape_text
      IMPORTING iv_text       TYPE string
                iv_line_break TYPE string DEFAULT '<br>'
                iv_preserve_whitespace TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(rv_html) TYPE string.
ENDCLASS.

CLASS lcl_chat_view IMPLEMENTATION.

  METHOD build_page.
    DATA lv_count TYPE i.
    DATA lv_status_html TYPE string.

    lv_count = lines( it_messages ).
    DATA(ls_range) = history_range( it_messages = it_messages iv_page = is_history-page ).
    IF iv_status IS INITIAL.
      lv_status_html = 'Ready'.
    ELSE.
      " 状态可能来自模型或 HTTP 错误消息。两个显示位置都按普通文字输出。
      lv_status_html = escape_text( iv_text = iv_status ).
    ENDIF.
    DATA(lv_pager) = CONV string( '' ).
    DATA(lv_chat_body) = CONV string( '' ).
    DATA(lv_scroll_page) = ls_range-page.
    DATA(scale) = is_history-font_scale.
    DATA(steps) = font_steps( ).
    IF NOT line_exists( steps[ table_line = scale ] ). scale = 100. ENDIF.
    IF is_history-reuse_open = abap_true.
      lv_chat_body = reuse_content( is_history ).
      lv_scroll_page = 1.
    ELSEIF is_history-skills-mode IS INITIAL.
      lv_pager = history_navigation( ls_range ).
      lv_chat_body = history( it_messages = it_messages is_range = ls_range it_run_logs = is_history-run_logs
        it_files = is_history-files ).
      IF is_history-show_live_run = abap_true AND it_messages IS NOT INITIAL.
        lv_chat_body = lv_chat_body && '<div id="chatLiveRun">'
          && execution_panel( is_run = is_history-live_run iv_live = abap_true iv_status = iv_status ) && '</div>'.
      ENDIF.
    ELSE.
      lv_chat_body = skill_content( is_history-skills ).
      lv_scroll_page = 1.
    ENDIF.

    DATA(css) = styles( ).
    rv_html =
      |<!DOCTYPE html><html class="fontScale{ scale }"><head>|
      && '<meta http-equiv="Content-Type" content="text/html; charset=utf-8">'
      && '<title>SAP AI Assistant</title>'
      && '<style type="text/css">' && css && font_styles( css ) && '</style>'
      && client_script( )
      && '</head>'
      && |<body data-view-token="{ escape_text( iv_text = CONV string( is_history-view_token ) ) }"|
      && | data-send-ticket="{ escape_text( iv_text = CONV string( is_history-send_ticket ) ) }" data-font-scale="{ scale }"|
      && | data-busy="{ is_history-busy }" data-paused="{ is_history-paused }" data-retry="{ is_history-retry_available }"|
      && ' onload="initChat()" onresize="fitChat()" onkeydown="chatPanelKey(event)">'
      && '<div class="layout" id="chatLayout">'
      && navigation( is_history )
      && '<div class="middle" id="chatMain" role="main">'
      && '<table class="mainTable" width="100%" cellspacing="0" cellpadding="0" border="0">'
      && page_header( iv_font_scale = scale iv_deep_mode = is_history-deep_mode )
      && '<tr><td class="chatCell" valign="top">'
      && '<div id="chatPager">' && lv_pager && '</div>'
      && |<div class="chat" id="chatHistory" data-history-page="{ lv_scroll_page }"><div class="chatInner">|
      && lv_chat_body
      && '</div></div></td></tr>'
      && input_area( iv_status_html = lv_status_html is_history = is_history )
      && '</table></div>'
      && context_panel( iv_session_no  = iv_session_no
                        iv_count       = lv_count
                        iv_status_html = lv_status_html
                        iv_registered_tools = iv_registered_tools )
      && '</div>'
      && '<iframe id="chatEventFrame" name="chatEventFrame" title="" class="chatBridge" tabindex="-1" aria-hidden="true"></iframe>'
      && '<iframe id="chatLinkFrame" name="chatLinkFrame" title="" class="chatBridge" tabindex="-1" aria-hidden="true"></iframe>'
      && '<iframe id="chatFontFrame" name="chatFontFrame" title="" class="chatBridge" tabindex="-1" aria-hidden="true"></iframe>'
      && '<iframe id="chatModeFrame" name="chatModeFrame" title="" class="chatBridge" tabindex="-1" aria-hidden="true"></iframe>'
      && '<iframe id="chatUpdateFrame" name="chatUpdateFrame" title="" class="chatBridge" tabindex="-1" aria-hidden="true"></iframe>'
      && '</body></html>'.
  ENDMETHOD.

  METHOD encode_patch.
    DATA(bytes) = cl_abap_codepage=>convert_to( source = iv_value codepage = 'UTF-8' ).
    CALL FUNCTION 'SCMS_BASE64_ENCODE_STR' EXPORTING input = bytes IMPORTING output = rv_base64.
  ENDMETHOD.

  METHOD build_update.
    CHECK strlen( is_history-view_token ) = 32 AND is_history-view_token CO '0123456789ABCDEF'
      AND is_history-send_ticket CO ' 0123456789ABCDEF'
      AND ( iv_patch = 'STATUS' OR iv_patch = 'RESULT' OR iv_patch = 'FONT' ).
    DATA(status) = COND string( WHEN iv_status IS INITIAL THEN 'Ready' ELSE iv_status ).
    DATA(range) = history_range( it_messages = it_messages iv_page = is_history-page ).
    DATA(busy) = COND i( WHEN is_history-busy = abap_true THEN 1 ELSE 0 ).
    DATA(paused) = COND i( WHEN is_history-paused = abap_true THEN 1 ELSE 0 ).
    DATA(retry) = COND i( WHEN is_history-retry_available = abap_true THEN 1 ELSE 0 ).
    DATA packet TYPE string_table.
    APPEND LINES OF VALUE string_table( ( CONV string( is_history-view_token ) ) ( |{ iv_revision }| ) ( iv_patch )
      ( |{ busy }| ) ( |{ paused }| ) ( |{ retry }| ) ( CONV string( is_history-send_ticket ) ) ( encode_patch( status ) )
      ( |{ is_history-font_scale }| ) ) TO packet.
    IF iv_patch = 'RESULT'.
      DATA(messages) = history( it_messages = it_messages is_range = range it_run_logs = is_history-run_logs
        it_files = is_history-files ).
      DATA(panel) = context_panel( iv_session_no = iv_session_no iv_count = lines( it_messages )
        iv_status_html = escape_text( status ) iv_registered_tools = iv_registered_tools ).
      APPEND LINES OF VALUE string_table( ( |{ range-page }| ) ( encode_patch( history_navigation( range ) ) )
        ( encode_patch( messages ) ) ( encode_patch( navigation( is_history ) ) ) ( encode_patch( panel ) )
        ( encode_patch( attachment( is_history ) ) ) ( |{ applied_skill_count( is_history-skills ) }| ) ) TO packet.
    ELSEIF iv_patch = 'STATUS'.
      DO 7 TIMES. APPEND INITIAL LINE TO packet. ENDDO.
    ENDIF.
    IF iv_patch <> 'FONT'.
      DATA(live_run) = COND string( WHEN is_history-show_live_run = abap_true
        THEN execution_panel( is_run = is_history-live_run iv_live = abap_true iv_status = status ) ).
      APPEND encode_patch( live_run ) TO packet.
    ENDIF.
    DATA(payload) = concat_lines_of( table = packet sep = '|' ).
    rv_html = '<!DOCTYPE html><html><head><meta http-equiv="Content-Type" content="text/html; charset=utf-8"></head><body>'
      && '<div id="zaiPacket" style="display:none">ZAI|' && payload && '</div>'
      && '<script type="text/javascript">(function(){var node=document.getElementById("zaiPacket");'
      && 'var packet=(node.textContent||node.innerText||node.innerHTML).replace(/\s+/g,"");'
      && 'try{if(typeof parent.receiveZaiPatch==="function"){parent.receiveZaiPatch(packet,window);return;}}catch(e){}'
      && 'if(parent.postMessage){parent.postMessage(packet,"*");}})();</script></body></html>'.
  ENDMETHOD.

  METHOD navigation.
    rv_html =
      '<div class="left" id="chatNav" role="navigation" aria-label="会话导航" tabindex="-1">'
      && '<div class="leftInner">'
      && '<div class="brand">SAP AI</div>'
      && '<div class="brandSub">Developer Assistant</div>'
      && '<button type="button" class="menuPrimary navAction"'
      && ' onclick="return requestSessionAction(&quot;NEW&quot;)">+ 新建会话</button>'.
    IF is_history-session_id IS INITIAL.
      rv_html = rv_html && '<button type="button" class="menu navAction" data-session-id=""'
        && ' onclick="return requestSessionAction(&quot;CLEAR&quot;,this)">清空当前对话</button>'.
    ENDIF.
    rv_html = rv_html && '<button type="button" class="menu navAction"'
      && ' onclick="return requestSkillAction(&quot;SKILL_MANAGE&quot;)">技能管理</button>'.
    rv_html = rv_html && '<button type="button" class="menu navAction"'
      && ' onclick="return requestReuseAction(&quot;REUSE_OPEN&quot;)">需求管理</button>'.
    rv_html = rv_html && '<button type="button" class="menu navAction"'
      && ' onclick="return requestReuseAction(&quot;REUSE_FROM_CHAT&quot;)">从对话生成技能</button>'.
    rv_html = rv_html && '<div class="section">Quick Actions</div>'
      && '<button type="button" class="menu quickButton" onclick="chooseQuick(&quot;Q2&quot;)">分析程序</button>'
      && session_navigation( is_history )
      && '<a class="menuDanger" href="SAPEVENT:EXIT">退出</a>'
      && '</div></div>'.
  ENDMETHOD.

  METHOD session_navigation.
    DATA lt_sessions TYPE ty_session_entries.
    DATA lv_pinned_count TYPE i.
    DATA lv_normal_group TYPE abap_bool.
    IF is_history-session_list_ok = abap_true.
      LOOP AT is_history-sessions INTO DATA(ls_entry).
        DATA(lv_key) = CONV string( ls_entry-conv_id ).
        IF strlen( lv_key ) = 32 AND lv_key CO '0123456789ABCDEFabcdef'.
          APPEND ls_entry TO lt_sessions.
        ENDIF.
      ENDLOOP.
      SORT lt_sessions BY pinned DESCENDING updated_at DESCENDING conv_id DESCENDING.
      DATA(lv_overflow) = gc_sessions_per_list + 1.
      IF lines( lt_sessions ) >= lv_overflow.
        DELETE lt_sessions FROM lv_overflow.
      ENDIF.
      LOOP AT lt_sessions TRANSPORTING NO FIELDS WHERE pinned = abap_true.
        ADD 1 TO lv_pinned_count.
      ENDLOOP.
      rv_html = |<div class="section">我的会话 { lines( lt_sessions ) }/{ gc_sessions_per_list }</div>|.
    ELSE.
      rv_html = '<div class="section">我的会话</div>'.
    ENDIF.
    IF is_history-save_failed = abap_true.
      rv_html = rv_html && '<div class="sessionNotice">当前会话未保存</div><div class="sessionActions">'
        && '<button type="button" onclick="return requestSessionAction(&quot;SESSION_RETRY&quot;)">重试保存</button>'
        && '<button type="button" onclick="return requestSessionAction(&quot;SESSION_COPY&quot;)">另存为新会话</button>'
        && '<button type="button" onclick="return requestSessionAction(&quot;SESSION_DISCARD&quot;)">舍弃未保存记录</button></div>'.
    ENDIF.
    IF is_history-session_list_ok = abap_false.
      rv_html = rv_html && '<div class="sessionNotice">暂时无法读取历史会话。</div>'.
      RETURN.
    ENDIF.
    IF lines( lt_sessions ) = gc_sessions_per_list.
      rv_html = rv_html && '<div class="sessionNotice sessionLimit">会话已满。保存新会话时会移除最早更新的未置顶会话。</div>'.
    ENDIF.
    rv_html = rv_html && |<div class="sessionGroup">置顶 { lv_pinned_count }/{ gc_pinned_per_list }</div>|.
    IF lt_sessions IS INITIAL.
      rv_html = rv_html && '<div class="sessionNotice">暂无历史会话。</div>'.
      RETURN.
    ENDIF.

    " 列表仅使用已授权会话的元数据，标题按文本转义。动作只提交会话键。
    LOOP AT lt_sessions INTO DATA(ls_session).
      IF ls_session-pinned = abap_false AND lv_normal_group = abap_false.
        rv_html = rv_html && '<div class="sessionGroup">最近会话</div>'.
        lv_normal_group = abap_true.
      ENDIF.
      DATA(lv_id) = CONV string( ls_session-conv_id ).
      DATA(lv_title) = escape_text( iv_text = CONV string( ls_session-title ) iv_line_break = ` ` ).
      DATA(lv_pin_action) = COND string( WHEN ls_session-pinned = abap_true THEN 'SESSION_UNPIN' ELSE 'SESSION_PIN' ).
      DATA(lv_pin_label) = COND string( WHEN ls_session-pinned = abap_true THEN '取消置顶' ELSE '置顶' ).
      IF lv_title IS INITIAL.
        lv_title = '未命名会话'.
      ENDIF.
      IF ls_session-conv_id = is_history-session_id.
        rv_html = rv_html && '<div class="sessionEntry sessionCurrent">'
          && |<div class="sessionTitle" aria-current="true" title="{ lv_title }">{ lv_title }</div>|.
      ELSE.
        rv_html = rv_html && '<div class="sessionEntry">'
          && |<button type="button" class="sessionTitle navAction" title="{ lv_title }" data-session-id="{ lv_id }"|
          && ' onclick="return requestSessionAction(&quot;SESSION_OPEN&quot;,this)">' && lv_title && '</button>'.
      ENDIF.
      rv_html = rv_html && session_time( ls_session-updated_at ) && '<div class="sessionActions">'
        && |<button type="button" data-session-id="{ lv_id }"|
        && | onclick="return requestSessionAction(&quot;{ lv_pin_action }&quot;,this)">{ lv_pin_label }</button>|.
      IF ls_session-pinned = abap_false.
        DATA(lv_current) = COND string( WHEN ls_session-conv_id = is_history-session_id THEN '1' ELSE '0' ).
        rv_html = rv_html && |<button type="button" data-session-id="{ lv_id }" data-session-current="{ lv_current }"|
          && | data-session-title="{ lv_title }" onclick="return requestSessionAction(&quot;SESSION_DELETE&quot;,this)">删除</button>|.
      ENDIF.
      rv_html = rv_html && '</div></div>'.
    ENDLOOP.
  ENDMETHOD.

  METHOD session_time.
    CHECK iv_stamp IS NOT INITIAL.
    DATA lv_day TYPE d.
    DATA lv_time TYPE t.
    DATA(lv_zone) = sy-zonlo.
    CONVERT TIME STAMP iv_stamp TIME ZONE lv_zone INTO DATE lv_day TIME lv_time.
    IF sy-subrc <> 0 OR lv_zone IS INITIAL.
      lv_zone = 'UTC'.
      CONVERT TIME STAMP iv_stamp TIME ZONE lv_zone INTO DATE lv_day TIME lv_time.
    ENDIF.
    CHECK sy-subrc = 0.
    DATA(lv_zone_html) = escape_text( CONV string( lv_zone ) ).
    rv_html = |<div class="sessionTime" title="更新时间（{ lv_zone_html }）">|
      && |{ lv_day+0(4) }-{ lv_day+4(2) }-{ lv_day+6(2) } { lv_time+0(2) }:{ lv_time+2(2) }</div>|.
  ENDMETHOD.

  METHOD reuse_content.
    DATA(heading) = COND string( WHEN history-reuse_dialog = abap_true THEN '从对话生成技能' ELSE '需求管理' ).
    rv_html = |<div class="skillBox" role="region" aria-labelledby="skillHeading"><h2 id="skillHeading">{ heading }</h2>|
      && '<button type="button" class="smallButton chatReturn" onclick="return requestReuseAction(&quot;REUSE_CLOSE&quot;)">返回聊天</button>'.
    IF history-reuse_detail-request_id IS NOT INITIAL.
      rv_html = rv_html && reuse_detail( history ) && '</div>'.
      RETURN.
    ENDIF.
    IF history-reuse_dialog = abap_true.
      IF history-reuse_feedback IS NOT INITIAL.
        rv_html = rv_html && |<p role="status">{ escape_text( history-reuse_feedback ) }</p>|.
      ENDIF.
      rv_html = rv_html && '<div class="skillHelp"><label>补充适用范围或业务规则<br>'
        && '<input id="reuseFocus" maxlength="600"></label> '
        && '<button type="button" onclick="return requestReuseAction(&quot;REUSE_DIALOG_RETRY&quot;)">按补充重新生成</button></div>'.
    ENDIF.
    IF history-reuse_dialog = abap_true AND history-reuse_draft-id IS NOT INITIAL.
      rv_html = rv_html && '<div class="skillPreview"><h3>技能预览</h3>'
        && |<p>{ escape_text( history-reuse_draft-title ) }</p><p>实现说明｜{ escape_text( history-reuse_draft-logic ) }</p>|.
      IF history-reuse_draft-tool_decision IS NOT INITIAL.
        rv_html = rv_html
          && |<p><strong>需新增业务工具｜{ escape_text( history-reuse_draft-tool_decision ) }</strong>|
          && | · { escape_text( history-reuse_draft-tool_reason ) }</p>|.
      ENDIF.
      rv_html = rv_html
        && '<h4>SKILL.md</h4>'
        && |<pre class="skillMarkdown">{ escape_text( iv_text = history-reuse_draft-markdown iv_preserve_whitespace = abap_true ) }</pre>|.
      IF history-reuse_draft-abap_draft IS NOT INITIAL.
        rv_html = rv_html && '<h4>ABAP 草稿</h4><p>这份草稿会一起打包，供开发者审阅。</p>'
          && |<pre class="skillMarkdown">{ escape_text( iv_text = history-reuse_draft-abap_draft iv_preserve_whitespace = abap_true ) }</pre>|.
      ELSEIF history-reuse_draft-require_tool = abap_true.
        rv_html = rv_html && '<p>本次尚未生成可供审阅的 ABAP 草稿，资料包会附上需求说明和技能草稿。</p>'.
      ENDIF.
      IF history-reuse_draft-tool_decision = '否'.
        rv_html = rv_html && |<button type="button" data-skill-etag="{ history-reuse_draft-id }"|
          && ' onclick="return requestReuseAction(&quot;REUSE_DOWNLOAD&quot;,this)">下载 SKILL.md</button>'
          && '<p>下载后可在「技能管理」上传使用。</p>'.
      ELSEIF history-reuse_draft-require_tool = abap_true.
        rv_html = rv_html && |<button type="button" data-skill-etag="{ history-reuse_draft-id }"|
          && ' onclick="return requestReuseAction(&quot;REUSE_SUBMIT&quot;,this)">确认提交并发送微信资料包</button>'.
      ENDIF.
      rv_html = rv_html && '</div>'.
    ENDIF.
    IF history-reuse_dialog = abap_true.
      rv_html = rv_html && '</div>'.
      RETURN.
    ENDIF.
    rv_html = rv_html && '<h3>已提交的开发需求</h3>'.
    IF history-reuse_requests IS INITIAL.
      rv_html = rv_html && '<p>暂无已提交的开发需求。</p>'.
    ENDIF.
    LOOP AT history-reuse_requests INTO DATA(row).
      rv_html = rv_html && |<div class="skillRow"><strong>{ escape_text( CONV string( row-title ) ) }</strong>|
        && | · { escape_text( CONV string( row-owner ) ) } · { escape_text( CONV string( row-work_status ) ) }|
        && |<p>{ escape_text( CONV string( row-logic ) ) }</p>|
        && |<button type="button" data-skill-id="{ row-request_id }"|
        && ' onclick="return requestReuseAction(&quot;REUSE_DETAILS&quot;,this)">查看详情</button></div>'.
    ENDLOOP.
    IF history-reuse_reviewer = abap_true. rv_html = rv_html && reuse_review( history ). ENDIF.
    rv_html = rv_html && '</div>'.
  ENDMETHOD.

  METHOD reuse_detail.
    DATA(row) = history-reuse_detail.
    DATA(delivery) = history-reuse_delivery.
    DATA(state) = COND string( WHEN delivery-status = 'FOUND'
      THEN |微信已接受 { delivery-accepted }，待发 { delivery-waiting }，需核对 { delivery-other }|
      WHEN delivery-status = 'RECORDED' THEN 'AstrBot 已接收，微信结果稍后查询'
      WHEN delivery-status = 'FAILED' THEN '派送失败，请联系管理员'
      WHEN delivery-status IS INITIAL THEN '暂无投递记录' ELSE '已进入待发队列' ).
    rv_html = '<div class="skillPreview"><button type="button"'
      && ' onclick="return requestReuseAction(&quot;REUSE_BACK&quot;)">返回需求列表</button>'
      && |<h3>{ escape_text( CONV string( row-title ) ) }</h3>|
      && |<p>需求号 { row-request_id } · 申请账号 { escape_text( CONV string( row-owner ) ) }</p>|
      && |<p>状态 { escape_text( CONV string( row-work_status ) ) } · { escape_text( state ) }</p>|
      && |<h4>实现说明</h4><p>{ escape_text( CONV string( row-logic ) ) }</p>|
      && |<button type="button" data-skill-id="{ row-request_id }"|
      && ' onclick="return requestReuseAction(&quot;REUSE_DETAILS&quot;,this)">刷新投递状态</button>'.
    IF history-reuse_legacy_zip = abap_true.
      rv_html = rv_html && |<button type="button" data-skill-id="{ row-request_id }"|
        && ' onclick="return requestReuseAction(&quot;REUSE_ZIP&quot;,this)">下载历史资料包</button>'.
    ENDIF.
    rv_html = rv_html && '</div>'.
  ENDMETHOD.

  METHOD reuse_review.
    rv_html = '<h3>业务工具审批</h3>'.
    IF history-reuse_candidates IS INITIAL.
      rv_html = rv_html && '<p>暂无已登记的业务工具候选版本。</p>'. RETURN.
    ENDIF.
    rv_html = rv_html && '<div class="skillHelp"><label>需求 <select id="reviewRequest">'.
    LOOP AT history-reuse_requests INTO DATA(req) WHERE require_tool = abap_true.
      rv_html = rv_html && |<option value="{ req-request_id }">{ escape_text( CONV string( req-title ) ) }</option>|.
    ENDLOOP.
    rv_html = rv_html && '</select></label><br><label>已登记的工具版本 <select id="reviewTool">'.
    DATA approval TYPE zai_reuse_appr.
    LOOP AT history-reuse_candidates INTO DATA(tool).
      CLEAR approval.
      READ TABLE history-reuse_approvals WITH KEY tool_name = tool-name revision = tool-revision INTO approval.
      rv_html = rv_html && |<option value="{ escape_text( CONV string( tool-name ) ) }" data-tag="{ approval-etag }">|
        && |{ escape_text( CONV string( tool-name ) ) } · { escape_text( CONV string( tool-revision ) ) }|
        && | · { escape_text( CONV string( approval-phase ) ) }</option>|.
    ENDLOOP.
    rv_html = rv_html && '</select></label><br><label>操作 <select id="reviewOperation">'
      && '<option value="APPROVE_TEST">批准试用</option><option value="PASS_TEST">登记试用通过</option>'
      && '<option value="PUBLISH">批准正式发布</option><option value="STOP">停用</option></select></label><br>'
      && '<label>试用 SAP 账号 <input id="reviewTester" maxlength="12"></label><br>'
      && '<label>验收记录 <input id="reviewEvidence" maxlength="160"></label><br>'
      && '<button type="button" onclick="return requestReuseAction(&quot;REUSE_REVIEW&quot;)">确认审批</button></div>'.
  ENDMETHOD.

  METHOD skill_content.
    DATA(lv_title) = COND string( WHEN is_panel-mode = 'ADMIN' THEN '技能管理' ELSE '本会话技能' ).
    rv_html = |<div class="skillBox" role="region" aria-labelledby="skillHeading"><h2 id="skillHeading">{ lv_title }</h2>|
      && '<button type="button" class="smallButton chatReturn" onclick="return requestSkillAction(&quot;SKILL_CLOSE&quot;)">返回对话</button>'.
    IF is_panel-list_error IS NOT INITIAL.
      rv_html = rv_html && |<div class="skillNotice" role="alert">{ escape_text( is_panel-list_error ) }</div>|.
    ENDIF.
    IF is_panel-mode = 'ADMIN'.
      rv_html = rv_html && skill_admin( is_panel ).
    ELSE.
      rv_html = rv_html && skill_selection( is_panel ).
    ENDIF.
    rv_html = rv_html && '</div>'.
  ENDMETHOD.

  METHOD skill_filters.
    DATA(personal) = COND string( WHEN is_panel-scope = 'P' THEN ' selected="selected"' ).
    DATA(global) = COND string( WHEN is_panel-scope = 'G' THEN ' selected="selected"' ).
    DATA(enabled) = COND string( WHEN is_panel-state = 'ENABLED' THEN ' selected="selected"' ).
    DATA(disabled) = COND string( WHEN is_panel-state = 'DISABLED' THEN ' selected="selected"' ).
    rv_html = '<div class="skillHelp">'.
    IF is_panel-inherits = abap_true.
      rv_html = rv_html && '<input type="hidden" id="skillScope" value="P">'.
    ELSE.
      rv_html = rv_html && '<label>范围 <select id="skillScope">'
        && |<option value="P"{ personal }>我的技能</option><option value="G"{ global }>全局技能</option>| && '</select></label> '.
    ENDIF.
    rv_html = rv_html && '<label>名称或用途 '
      && |<input id="skillKeyword" maxlength="100" value="{ escape_text( is_panel-keyword ) }"></label> |.
    IF is_panel-mode = 'ADMIN'.
      rv_html = rv_html && '<label>状态 <select id="skillState"><option value="">全部</option>'
        && |<option value="ENABLED"{ enabled }>已启用</option><option value="DISABLED"{ disabled }>已停用</option>|
        && '</select></label> '.
      IF is_panel-can_manage = abap_true.
        rv_html = rv_html && '<label>他人账号（仅个人库） '
          && |<input id="skillOwner" maxlength="12" value="{ escape_text( CONV string( is_panel-owner ) ) }"></label> |.
      ENDIF.
    ENDIF.
    rv_html = rv_html && '<button type="button" onclick="return requestSkillAction(&quot;SKILL_FILTER&quot;)">查询</button></div>'.
  ENDMETHOD.

  METHOD skill_pages.
    IF is_panel-after_id IS NOT INITIAL.
      rv_html = '<button type="button" onclick="return requestSkillAction(&quot;SKILL_FIRST&quot;)">回到首页</button> '.
    ENDIF.
    IF is_panel-next_id IS NOT INITIAL.
      rv_html = rv_html && |<button type="button" data-skill-id="{ escape_text( is_panel-next_id ) }"|
        && ' onclick="return requestSkillAction(&quot;SKILL_NEXT&quot;,this)">下一页</button>'.
    ENDIF.
  ENDMETHOD.

  METHOD skill_deploy_label.
    CASE iv_mode.
      WHEN 'A'. rv_label = '全局部署 · 每问使用'.
      WHEN 'M'. rv_label = '全局部署 · 按场景使用'.
    ENDCASE.
  ENDMETHOD.

  METHOD skill_admin.
    rv_html = '<div class="skillHelp"><p><strong>技能怎么用</strong>　技能可以指导 AI 查资料和回答。</p>'
      && '<p>上传 SKILL.md，确认保存并启用后，在「本会话技能」中选择。</p>'.
    IF is_panel-can_manage = abap_true AND is_panel-scope = 'G'.
      rv_html = rv_html && '<p><strong>按场景使用（推荐）</strong>：仅在问题符合技能用途时加载，适合查接口、找增强等专项任务。</p>'
        && '<p><strong>每问使用</strong>：在适用会话的每个新问题加载规则，适合通用的表达要求。</p>'
        && '<p>部署后在「本会话技能」查看。ABAP 开头的账号默认不应用，可手动启用。各会话可单独停用。</p>'.
    ENDIF.
    rv_html = rv_html && '</div>' && skill_filters( is_panel ).
    DATA(can_edit) = boolc( is_panel-scope = 'P' OR is_panel-can_manage = abap_true ).
    IF can_edit = abap_true.
      rv_html = rv_html && '<button type="button" class="smallButton"'
        && ' onclick="return requestSkillAction(&quot;SKILL_UPLOAD&quot;)">上传 SKILL.md</button>'.
      IF is_panel-editor IS NOT INITIAL.
        DATA(markdown) = escape_text( iv_text = is_panel-editor iv_preserve_whitespace = abap_true ).
        rv_html = rv_html && '<div class="skillPreview"><label for="skillEditor">编辑 SKILL.md</label>'
          && |<textarea id="skillEditor" class="skillMarkdown" rows="11" oninput="skillEditorDirty()">{ markdown }</textarea>|
          && '<button type="button" onclick="return requestSkillAction(&quot;SKILL_REVIEW&quot;)">校验并预览</button>'
          && '<button type="button" onclick="return requestSkillAction(&quot;SKILL_CANCEL&quot;)">取消</button></div>'.
      ENDIF.
    ENDIF.
    IF is_panel-preview_token IS NOT INITIAL.
      DATA(lv_preview_action) = COND string( WHEN is_panel-preview-etag IS INITIAL THEN '确认保存' ELSE '确认替换' ).
      DATA(lv_preview_note) = COND string( WHEN is_panel-preview-etag IS INITIAL THEN '首次保存后为停用状态。'
        WHEN is_panel-preview-deploy_mode IS NOT INITIAL THEN '替换将影响当前客户端继承该技能的会话。'
        ELSE '替换后保留当前启停状态。' ).
      DATA(lv_name) = escape_text( is_panel-preview-name ).
      DATA(lv_id) = escape_text( is_panel-preview-skill_id ).
      DATA(lv_key) = escape_text( CONV string( is_panel-preview_token ) ).
      DATA(scope_label) = COND string( WHEN is_panel-scope = 'G' THEN '全局技能' ELSE '个人技能' ).
      rv_html = rv_html && '<div class="skillPreview"><h3>保存预览</h3>'
        && |<div><strong>{ lv_name }</strong> ({ lv_id }) · { scope_label }</div><p>{ lv_preview_note }</p>|
        && |<p>{ escape_text( is_panel-preview-description ) }</p>| && skill_tools( is_panel-preview )
        && |<pre class="skillMarkdown">{ escape_text( iv_text = is_panel-preview_markdown iv_preserve_whitespace = abap_true ) }</pre>|
        && |<button type="button" id="skillConfirmSave" data-skill-etag="{ lv_key }"|
        && | onclick="return requestSkillAction(&quot;SKILL_INSTALL&quot;,this)">{ lv_preview_action }</button>|
        && '<button type="button" onclick="return requestSkillAction(&quot;SKILL_CANCEL&quot;)">取消</button></div>'.
    ENDIF.
    IF is_panel-publish_token IS NOT INITIAL.
      DATA(publish_note) = COND string( WHEN is_panel-publish_target-deploy_mode IS NOT INITIAL
        THEN '同名全局技能已部署，替换将影响当前客户端继承该技能的会话。'
        WHEN is_panel-publish_target-etag IS NOT INITIAL THEN '发布将替换现有同名全局技能。'
        ELSE '发布将建立可选的全局副本。' ).
      rv_html = rv_html && '<div class="skillPreview"><h3>发布到全局</h3>'
        && |<p>{ escape_text( is_panel-publish_source-name ) } · { publish_note }</p>|
        && |<p>待发布：{ escape_text( is_panel-publish_source-description ) }</p>|
        && skill_tools( is_panel-publish_source ).
      IF is_panel-publish_target-etag IS NOT INITIAL.
        rv_html = rv_html && |<p>现有全局：{ escape_text( is_panel-publish_target-description ) }</p>|
          && skill_tools( is_panel-publish_target ).
      ENDIF.
      rv_html = rv_html && |<button type="button" data-skill-etag="{ is_panel-publish_token }"|
        && ' onclick="return requestSkillAction(&quot;SKILL_PUBLISH&quot;,this)">确认发布</button>'
        && '<button type="button" onclick="return requestSkillAction(&quot;SKILL_CANCEL&quot;)">取消</button></div>'.
    ENDIF.

    IF is_panel-list_error IS NOT INITIAL. RETURN. ENDIF.
    rv_html = rv_html && '<h3>技能列表</h3>'.
    IF is_panel-entries IS INITIAL. rv_html = rv_html && '<p>没有匹配的技能。</p>'. ENDIF.
    LOOP AT is_panel-entries INTO DATA(entry).
      lv_name = escape_text( iv_text = entry-name iv_line_break = ' ' ).
      lv_id = escape_text( iv_text = entry-skill_id iv_line_break = ' ' ).
      lv_key = escape_text( iv_text = CONV string( entry-etag ) iv_line_break = ' ' ).
      DATA(lv_state) = COND string( WHEN entry-enabled = abap_true THEN '已启用' ELSE '已停用' ).
      DATA(lv_label) = COND string( WHEN entry-enabled = abap_true THEN '停用' ELSE '启用' ).
      DATA(lv_operation) = COND string( WHEN entry-enabled = abap_true THEN 'SKILL_DISABLE' ELSE 'SKILL_ENABLE' ).
      DATA(deployed) = skill_deploy_label( entry-deploy_mode ).
      DATA(attrs) = | data-skill-id="{ lv_id }" data-skill-etag="{ lv_key }" data-skill-title="{ lv_name }"|
        && | data-skill-deployed="{ entry-deploy_mode }"|.
      rv_html = rv_html && '<div class="skillRow">'
        && |<strong>{ lv_name }</strong> ({ lv_id }) <span class="skillState">{ lv_state } { deployed }</span>|
        && |<p>{ escape_text( entry-description ) }</p>| && skill_tools( entry ).
      IF can_edit = abap_true.
        rv_html = rv_html && |<button type="button"{ attrs }|
          && ' onclick="return requestSkillAction(&quot;SKILL_EDIT&quot;,this)">编辑</button> '
          && |<button type="button"{ attrs }|
          && | onclick="return requestSkillAction(&quot;{ lv_operation }&quot;,this)">{ lv_label }</button> |
          && |<button type="button"{ attrs }|
          && ' onclick="return requestSkillAction(&quot;SKILL_DELETE&quot;,this)">卸载</button> '.
        IF entry-scope = 'P' AND is_panel-can_manage = abap_true.
          rv_html = rv_html && |<button type="button"{ attrs }|
            && ' onclick="return requestSkillAction(&quot;SKILL_PUBLISH_PREVIEW&quot;,this)">发布到全局</button>'.
        ENDIF.
        IF entry-scope = 'G' AND entry-enabled = abap_true.
          rv_html = rv_html && |<button type="button"{ attrs }|
            && ' onclick="return requestSkillAction(&quot;SKILL_DEPLOY_M&quot;,this)">一键部署（按场景）</button> '
            && |<button type="button"{ attrs }|
            && ' onclick="return requestSkillAction(&quot;SKILL_DEPLOY_A&quot;,this)">部署（每问使用）</button> '.
          IF entry-deploy_mode IS NOT INITIAL.
            rv_html = rv_html && |<button type="button"{ attrs }|
              && ' onclick="return requestSkillAction(&quot;SKILL_REVOKE&quot;,this)">撤回部署</button>'.
          ENDIF.
        ENDIF.
      ENDIF.
      rv_html = rv_html && '</div>'.
    ENDLOOP.
    rv_html = rv_html && skill_pages( is_panel ).
  ENDMETHOD.

  METHOD skill_tools.
    IF is_entry-allowed_tools IS NOT INITIAL.
      DATA(tools) = concat_lines_of( table = is_entry-allowed_tools
                                    sep = '、' ).
      rv_html = |<p>技能工具 { escape_text( tools ) }</p>|.
    ENDIF.
    IF is_entry-first_tool IS NOT INITIAL.
      DATA(first_tool) = escape_text( is_entry-first_tool ).
      rv_html = rv_html && |<p>首个工具 { first_tool }</p>|.
    ENDIF.
  ENDMETHOD.

  METHOD applied_skill_count.
    DATA active TYPE HASHED TABLE OF string WITH UNIQUE KEY table_line.
    LOOP AT is_panel-selection INTO DATA(raw).
      DATA(ref) = lcl_chat_skill_runtime=>canonical_ref( raw ).
      CHECK ref IS NOT INITIAL.
      " 普通账号的全局技能从当前部署清单计入，避免旧手选重复或覆盖会话停用。
      IF is_panel-inherits = abap_false OR ref(2) = 'P:'.
        INSERT ref INTO TABLE active.
      ENDIF.
    ENDLOOP.
    LOOP AT is_panel-inherited INTO DATA(deployed).
      ref = |G:{ deployed-skill_id }|.
      IF lcl_chat_skill_runtime=>deployment_applies( iv_ref = ref iv_inherits = is_panel-inherits
          it_selected = is_panel-selection it_muted = is_panel-muted_deployments ) = abap_true.
        INSERT ref INTO TABLE active.
      ENDIF.
    ENDLOOP.
    count = lines( active ).
  ENDMETHOD.

  METHOD skill_selection.
    rv_html = '<p>可按页选择当前会话使用的技能。应用选择后，其他页已选技能继续保留。</p>'
      && skill_filters( is_panel ).
    IF is_panel-inherited IS NOT INITIAL.
      rv_html = rv_html && '<h3>已部署的技能</h3><p>在这里应用或停用，只影响当前会话。</p>'.
      LOOP AT is_panel-inherited INTO DATA(inherited).
        DATA(label) = skill_deploy_label( inherited-deploy_mode ).
        DATA(deployed_ref) = |G:{ inherited-skill_id }|.
        DATA(applied) = lcl_chat_skill_runtime=>deployment_applies( iv_ref = deployed_ref iv_inherits = is_panel-inherits
          it_selected = is_panel-selection it_muted = is_panel-muted_deployments ).
        DATA(state) = COND string( WHEN applied = abap_true THEN '本会话已应用' ELSE '本会话未应用' ).
        DATA(action) = COND string( WHEN applied = abap_true THEN 'SKILL_MUTE_DEPLOYED' ELSE 'SKILL_APPLY_DEPLOYED' ).
        DATA(button) = COND string( WHEN applied = abap_true THEN '本会话停用' ELSE '应用到本会话' ).
        rv_html = rv_html && '<div class="skillRow">'
          && |<strong>{ escape_text( inherited-name ) }</strong> <span class="skillState">{ label } · { state }</span>|
          && |<p>{ escape_text( inherited-description ) }</p>|
          && |<button type="button" data-skill-id="{ escape_text( inherited-skill_id ) }"|
          && | onclick="return requestSkillAction(&quot;{ action }&quot;,this)">{ button }</button></div>|.
      ENDLOOP.
    ENDIF.
    IF is_panel-selection IS NOT INITIAL.
      rv_html = rv_html && '<button type="button" class="smallButton"'
        && ' onclick="return requestSkillAction(&quot;SKILL_CLEAR&quot;)">清空手选技能</button>'.
    ENDIF.
    IF is_panel-list_error IS NOT INITIAL. RETURN. ENDIF.
    IF is_panel-entries IS INITIAL. rv_html = rv_html && '<p>没有匹配的已启用技能。</p>'. ENDIF.
    rv_html = rv_html && '<div id="skillSelection">'.
    LOOP AT is_panel-entries INTO DATA(entry) WHERE enabled = abap_true.
      IF entry-scope = 'G' AND entry-deploy_mode IS NOT INITIAL. CONTINUE. ENDIF.
      DATA(ref) = |{ entry-scope }:{ entry-skill_id }|.
      DATA(lv_id) = escape_text( ref ).
      DATA(lv_checked) = COND string( WHEN line_exists( is_panel-selection[ table_line = ref ] )
        OR ( entry-scope = 'G' AND line_exists( is_panel-selection[ table_line = entry-skill_id ] ) )
        THEN ' checked="checked"' ).
      rv_html = rv_html && '<div class="skillRow"><label>'
        && |<input type="checkbox" value="{ lv_id }"{ lv_checked }><strong>{ escape_text( entry-name ) }</strong></label>|
        && COND string( WHEN entry-scope = 'P' THEN ' <span class="skillState">个人技能</span>'
          ELSE ' <span class="skillState">全局技能</span>' )
        && |<p>{ escape_text( entry-description ) }</p></div>|.
    ENDLOOP.
    rv_html = rv_html && '</div><button type="button" class="smallButton"'
      && ' onclick="return requestSkillAction(&quot;SKILL_APPLY&quot;)">应用选择</button>'
      && skill_pages( is_panel ).
  ENDMETHOD.

  METHOD page_header.
    DATA(normal_pressed) = COND string( WHEN iv_deep_mode = abap_true THEN 'false' ELSE 'true' ).
    DATA(deep_pressed) = COND string( WHEN iv_deep_mode = abap_true THEN 'true' ELSE 'false' ).
    rv_html =
      '<tr>'
      && '<td class="header" id="chatHeader">'
      && '<table class="headerBar" width="100%" cellspacing="0" cellpadding="0" border="0">'
      && '<tr>'
      && '<td class="headerInfo" valign="middle">'
      && '<div class="headerTitle">SAP AI Assistant</div>'
      && '<div class="headerSub">ABAP Developer Assistant</div>'
      && '</td>'
      && '<td class="headerModes" valign="middle">'
      && '<span class="chatModes" role="group" aria-label="问答模式">'
      && |<button id="chatNormal" type="button" aria-pressed="{ normal_pressed }"|
      && ' onmousedown="return keepDraftFocus();" onclick="return selectChatMode(&quot;normal&quot;)">普通问答</button> '
      && |<button id="chatDeep" type="button" aria-pressed="{ deep_pressed }"|
      && ' onmousedown="return keepDraftFocus();" onclick="return selectChatMode(&quot;deep&quot;)">深度查证</button></span>'
      && '</td>'
      && '<td class="headerModel" valign="middle">'
      && '<span class="modelName">AstrBot</span>'
      && '<span class="fontControls" role="group" aria-label="页面字号">'
      && '<button type="button" id="fontDecrease" aria-label="缩小字号" onmousedown="return keepDraftFocus();" onclick="return adjustFont(-1);">A−</button>'
      && '<button type="button" id="fontScale" aria-label="恢复默认字号" onmousedown="return keepDraftFocus();"'
      && | onclick="return adjustFont(0);">{ iv_font_scale }%</button>|
      && '<button type="button" id="fontIncrease" aria-label="放大字号" onmousedown="return keepDraftFocus();" onclick="return adjustFont(1);">A+</button></span>'
      && '<span class="panelControls">'
      && '<button type="button" id="navToggle" aria-controls="chatNav" aria-expanded="false"'
      && ' onclick="toggleChatPanel(this)">导航</button> '
      && '<button type="button" id="contextToggle" aria-controls="chatContext" aria-expanded="false"'
      && ' onclick="toggleChatPanel(this)">上下文</button></span>'
      && '</td>'
      && '</tr>'
      && '</table>'
      && '</td>'
      && '</tr>'.
  ENDMETHOD.

  METHOD history_range.
    DATA starts TYPE STANDARD TABLE OF i WITH EMPTY KEY.
    LOOP AT it_messages TRANSPORTING NO FIELDS WHERE role = zif_llm_client=>role_user.
      APPEND sy-tabix TO starts.
    ENDLOOP.
    rs_range-first = 1.
    rs_range-last = lines( it_messages ).
    DATA(questions) = lines( starts ).
    CHECK questions > gc_questions_per_page.
    rs_range-last_page = ( questions - 1 ) DIV gc_questions_per_page.
    rs_range-page = nmin( val1 = rs_range-last_page val2 = nmax( val1 = 0 val2 = iv_page ) ).
    DATA(last_question) = questions - rs_range-page * gc_questions_per_page.
    DATA(first_question) = last_question - gc_questions_per_page + 1.
    IF first_question > 1. rs_range-first = starts[ first_question ]. ENDIF.
    IF last_question < questions.
      DATA(next_question) = last_question + 1.
      rs_range-last = starts[ next_question ] - 1.
    ENDIF.
  ENDMETHOD.

  METHOD history_navigation.
    CHECK is_range-last_page > 0.
    rv_html = '<div class="historyNav" aria-label="对话分页">'.
    IF is_range-page < is_range-last_page.
      rv_html = rv_html && '<button type="button" onclick="return requestDraft(&quot;HISTORY_OLDER&quot;)">更早的对话</button>'.
    ENDIF.
    IF is_range-page > 0.
      rv_html = rv_html && '<button type="button" onclick="return requestDraft(&quot;HISTORY_NEWER&quot;)">较新的对话</button>'.
    ENDIF.
    rv_html = rv_html && |<span>第 { is_range-last_page - is_range-page + 1 } / { is_range-last_page + 1 } 页</span></div>|.
  ENDMETHOD.

  METHOD history.
    DATA lv_requests TYPE i.
    DATA lv_bubble TYPE string.
    DATA lv_content TYPE string.
    DATA lv_role TYPE string.
    DATA lv_turn_html TYPE string.
    DATA lv_detail_key TYPE string.
    DATA lt_rounds TYPE string_table.
    FIELD-SYMBOLS <message> LIKE LINE OF it_messages.
    DATA(question) = 0.
    DATA(before_page) = is_range-first - 1.
    IF before_page > 0.
      LOOP AT it_messages TRANSPORTING NO FIELDS TO before_page WHERE role = zif_llm_client=>role_user.
        ADD 1 TO question.
      ENDLOOP.
    ENDIF.

    LOOP AT it_messages ASSIGNING <message> FROM is_range-first TO is_range-last.
      CASE <message>-role.
        WHEN zif_llm_client=>role_user.
          rv_html = rv_html && tool_chain( it_rounds = lt_rounds iv_requests = lv_requests iv_detail_key = lv_detail_key ) && lv_turn_html.
          rv_html = rv_html && file_links( it_files = it_files iv_question = question ).
          CLEAR: lv_requests, lt_rounds, lv_turn_html, lv_detail_key.
          ADD 1 TO question.
          lv_content = escape_text( iv_text = <message>-content ).
          lv_bubble = '<div class="msg msgUser" data-question="1"><div class="role">YOU</div><div class="bubble bubbleUser">'.
          rv_html = rv_html && lv_bubble && lv_content && '</div></div>'.
          READ TABLE it_run_logs WITH TABLE KEY question = question INTO DATA(run_log).
          IF sy-subrc = 0. rv_html = rv_html && execution_panel( run_log ). ENDIF.
          CONTINUE.

        WHEN zif_llm_client=>role_assistant.
          IF <message>-tool_calls IS NOT INITIAL.
            IF lv_detail_key IS INITIAL.
              lv_detail_key = <message>-tool_calls[ 1 ]-id.
              IF lv_detail_key IS INITIAL. lv_detail_key = |message-{ sy-tabix }|. ENDIF.
            ENDIF.
            lv_requests = lv_requests + lines( <message>-tool_calls ).
            APPEND tool_round( is_message = <message> iv_round = lines( lt_rounds ) + 1 ) TO lt_rounds.
          ENDIF.
          " 只有可见正文才生成回答气泡。
          FIND REGEX '[^[:space:]]' IN <message>-content.
          IF sy-subrc <> 0.
            CONTINUE.
          ENDIF.
          IF <message>-name = 'ZAI_HISTORY_QUERY'.
            " 旧会话只保留查询摘要，隐藏没有返回数据的摘要。
            FIND REGEX '。查询返回 [1-9][0-9]* 行。' IN <message>-content.
            IF sy-subrc <> 0. CONTINUE. ENDIF.
          ENDIF.
          IF <message>-name = lcl_chat_evidence=>message_name.
            lv_turn_html = lv_turn_html && '<div class="msg msgAi"><div class="role">模型</div>'
              && '<div class="bubble bubbleAi">' && evidence_answer( <message>-content ) && '</div></div>'.
            CONTINUE.
          ENDIF.
          " 先让 PRE 保护模型原文的缩进，再按 Markdown 排版。SPAN 保留正文开头的换行。
          " 换行用字符引用穿过 HTML Viewer 的固定宽度传输行，与源码行号无关。
          lv_content = escape_text( iv_text = <message>-content iv_line_break = '&#10;' ).
          lv_content = '<pre class="replyRaw"><span>' && lv_content && '</span></pre>'.
          lv_role = COND string( WHEN <message>-name = 'ZAI_HISTORY_QUERY' THEN 'SAP 表查询摘要' ELSE '模型' ).
          lv_bubble = |<div class="msg msgAi"><div class="role">{ lv_role }</div><div class="bubble bubbleAi markdownReply">|.

        WHEN zif_llm_client=>role_tool.
          IF <message>-name = zcl_ai_tool_read_table_data=>gc_name.
            lv_turn_html = lv_turn_html && table_data_result( <message>-content ).
          ENDIF.
          CONTINUE.

        WHEN OTHERS.
          " 系统消息留在框架历史中。
          CONTINUE.
      ENDCASE.
      lv_turn_html = lv_turn_html && lv_bubble && lv_content && '</div></div>'.
    ENDLOOP.
    rv_html = rv_html && tool_chain( it_rounds = lt_rounds iv_requests = lv_requests iv_detail_key = lv_detail_key ) && lv_turn_html.
    rv_html = rv_html && file_links( it_files = it_files iv_question = question ).
    " 新会话已有一条内部系统消息，按可见内容判断是否给出输入提示。
    IF rv_html IS INITIAL.
      rv_html = '<div class="empty" id="chatEmpty"><div>请输入问题开始对话。</div>'
        && '<div>也可以从导航选择快捷操作，填写程序名或错误描述。</div></div>'.
    ENDIF.
  ENDMETHOD.

  METHOD file_links.
    LOOP AT it_files INTO DATA(card) WHERE question = iv_question.
      IF html IS INITIAL. html = '<div class="msg chatFiles" aria-label="下载文件">'. ENDIF.
      DATA(title) = escape_text( card-file-filename ).
      html = html && |<div><button class="toolToggle" type="button" data-file-id="{ card-file-id }"|
        && | onclick="return downloadChatFile(this)">下载 { title }</button>|.
      IF card-file-row_count > 0.
        html = html && | <span>{ card-file-row_count } 行|.
        IF card-file-limited = abap_true. html = html && ' · 本次结果有截断'. ENDIF.
        html = html && '</span>'.
      ENDIF.
      html = html && '</div>'.
    ENDLOOP.
    IF html IS NOT INITIAL. html = html && '</div>'. ENDIF.
  ENDMETHOD.

  METHOD evidence_answer.
    DATA(answer) = VALUE lcl_chat_evidence=>ty_answer( ).
    TRY.
        zcl_llm_common=>from_json( EXPORTING json = content CHANGING data = answer ).
      CATCH cx_root.
        rv_html = '<div>无法显示这条答复的证据。</div>'.
        RETURN.
    ENDTRY.
    rv_html = '<div class="evidenceAnswer">'.
    IF answer-boundary IS NOT INITIAL.
      rv_html = rv_html && '<p>' && escape_text( answer-boundary ) && '</p>'.
    ENDIF.
    IF answer-raw_text IS NOT INITIAL.
      rv_html = rv_html && '<div class="markdownReply"><pre class="replyRaw"><span>'
        && escape_text( iv_text = answer-raw_text iv_line_break = '&#10;' ) && '</span></pre></div>'.
    ENDIF.
    IF answer-notice IS NOT INITIAL.
      rv_html = rv_html && '<p>' && escape_text( answer-notice ) && '</p>'.
    ENDIF.
    DATA(position) = 0.
    LOOP AT answer-items INTO DATA(item).
      ADD 1 TO position.
      rv_html = rv_html && '<div class="evidenceClaim"><span class="evidenceKind">'
        && escape_text( lcl_chat_evidence=>label( item-kind ) ) && '</span> '
        && escape_text( item-text ).
      DATA(reference) = 0.
      LOOP AT item-receipts INTO DATA(card).
        ADD 1 TO reference.
        DATA(key) = escape( val = |evidence-{ card-call_id }-{ position }-{ reference }|
                            format = cl_abap_format=>e_html_attr ).
        DATA(title) = |{ card-tool } { card-location }|.
        rv_html = rv_html && '<div class="evidenceReference">'
          && |<button type="button" class="toolToggle" data-detail-key="{ key }" aria-expanded="false"|
          && | onclick="return toggleToolDetails(this)">查看证据 · { escape_text( title ) }</button>|
          && '<div class="toolDetails" style="display:none" aria-hidden="true"><pre>'
          && escape_text( iv_text = card-excerpt iv_line_break = '&#10;' ) && '</pre></div></div>'.
      ENDLOOP.
      rv_html = rv_html && '</div>'.
    ENDLOOP.
    rv_html = rv_html && '</div>'.
  ENDMETHOD.

  METHOD execution_panel.
    DATA steps TYPE string_table.
    DATA rows TYPE i.
    IF is_run-progress-image_started = abap_true. APPEND '已发起附件读取' TO steps. ENDIF.
    IF is_run-progress-model_started = abap_true. APPEND '已请求模型回复' TO steps. ENDIF.
    " 存档只含按轮次和名称去重的进度，不能还原实时消息中的工具参数和提案顺序。
    IF is_run-deep = abap_true OR iv_live = abap_false.
      DATA round TYPE i.
      DATA names TYPE string_table.
      LOOP AT is_run-progress-tools INTO DATA(tool).
        IF round <> tool-round_number AND names IS NOT INITIAL.
          APPEND |第 { round } 轮 · { concat_lines_of( table = names sep = '、' ) }| TO steps.
          ADD 1 TO rows.
          CLEAR names.
        ENDIF.
        round = tool-round_number.
        APPEND tool-tool_name TO names.
      ENDLOOP.
      IF names IS NOT INITIAL.
        APPEND |第 { round } 轮 · { concat_lines_of( table = names sep = '、' ) }| TO steps.
        ADD 1 TO rows.
      ENDIF.
    ELSEIF is_run-progress-tools IS NOT INITIAL.
      APPEND '已发起 SAP 只读工具调用' TO steps.
    ENDIF.
    IF is_run-reconnected = abap_true. APPEND '连接中断后尝试接回原任务' TO steps. ENDIF.
    IF is_run-progress-summary_started = abap_true. APPEND '已进入结果整理' TO steps. ENDIF.
    DATA(title) = COND string( WHEN rows > 0 THEN |执行记录（{ rows } 轮）| ELSE '执行记录' ).
    rv_html = '<div class="executionRecord">'.
    IF iv_live = abap_true.
      rv_html = rv_html && |<div class="executionStatus">{ escape_text( iv_text = iv_status ) }</div>|.
    ELSE.
      rv_html = rv_html && |<button type="button" class="executionToggle" data-detail-key="execution-{ is_run-question }"|
        && | aria-expanded="false" onclick="return toggleToolDetails(this)">{ title }</button>|
        && '<div class="executionDetails" style="display:none" aria-hidden="true">'.
      IF rows > 0.
        rv_html = rv_html && '<div class="executionStatus">工具进度摘要，同轮同名工具已合并，不含参数和执行结果。</div>'.
      ENDIF.
      IF steps IS INITIAL. APPEND '后台请求已结束' TO steps. ENDIF.
    ENDIF.
    IF steps IS NOT INITIAL.
      rv_html = rv_html && '<ol class="executionSteps">'.
      LOOP AT steps INTO DATA(step).
        rv_html = rv_html && |<li>{ escape_text( iv_text = step ) }</li>|.
      ENDLOOP.
      rv_html = rv_html && '</ol>'.
    ENDIF.
    IF iv_live = abap_false. rv_html = rv_html && '</div>'. ENDIF.
    rv_html = rv_html && '</div>'.
  ENDMETHOD.

  METHOD table_data_result.
    DATA result TYPE zcl_ai_tool_read_table_data=>ty_result.
    TRY.
        zcl_llm_common=>from_json( EXPORTING json = iv_content CHANGING data = result ).
      CATCH cx_root.
        RETURN.
    ENDTRY.
    CHECK result-status = 'OK' AND result-columns IS NOT INITIAL AND result-rows IS NOT INITIAL.
    DATA(column_count) = lines( result-columns ).
    LOOP AT result-rows ASSIGNING FIELD-SYMBOL(<row>).
      IF lines( <row>-cells ) <> column_count. RETURN. ENDIF.
    ENDLOOP.
    DATA(summary) = |已返回 { lines( result-rows ) } 行。|.
    IF result-more_rows = abap_true. summary = summary && '还有更多符合条件的行。'. ENDIF.

    DATA fragments TYPE string_table.
    APPEND '<div class="msg msgAi"><div class="role">SAP 表查询结果</div><div class="bubble bubbleAi tableDataResult">' TO fragments.
    APPEND |<div>{ escape_text( iv_text = summary ) }</div>| TO fragments.
    IF result-message IS NOT INITIAL.
      APPEND |<div>{ escape_text( iv_text = result-message ) }</div>| TO fragments.
    ENDIF.
    IF result-mode = 'SOURCE_SELECT' AND result-physical_include IS NOT INITIAL AND result-line > 0.
      DATA(source_note) = |活动源码 { result-physical_include }:{ result-line }|.
      IF result-projection_limited = abap_true.
        source_note = source_note && '。星号按获准字段展示。'.
      ENDIF.
      APPEND |<div>{ escape_text( iv_text = source_note ) }</div>| TO fragments.
    ELSEIF result-mode = 'SELECT' AND result-projection_note IS NOT INITIAL.
      " 通配列说明由查询工具生成，和返回行数分开显示。
      APPEND |<div>{ escape_text( iv_text = result-projection_note ) }</div>| TO fragments.
    ENDIF.
    " 直接按工具回执的顺序输出列与值。
    APPEND '<div class="replyTableWrap" role="region" aria-label="SAP 查询数据" tabindex="0">' TO fragments.
    APPEND '<table class="replyTable"><thead><tr>' TO fragments.
    LOOP AT result-columns ASSIGNING FIELD-SYMBOL(<column>).
      DATA(label) = escape_text( iv_text = <column>-label iv_preserve_whitespace = abap_true ).
      DATA(source_title) = COND string( WHEN <column>-source_table IS NOT INITIAL AND <column>-source_field IS NOT INITIAL
        THEN | title="{ escape_text( iv_text = |{ <column>-source_table }.{ <column>-source_field }| ) }"| ).
      APPEND |<th scope="col"{ source_title }><pre class="tableDataText"><span>{ label }</span></pre></th>| TO fragments.
    ENDLOOP.
    APPEND '</tr></thead><tbody>' TO fragments.
    LOOP AT result-rows ASSIGNING <row>.
      APPEND '<tr>' TO fragments.
      LOOP AT <row>-cells ASSIGNING FIELD-SYMBOL(<cell>).
        IF <cell>-is_null = abap_true.
          APPEND '<td><span class="tableDataNull" title="数据库 NULL">NULL</span></td>' TO fragments.
        ELSE.
          DATA(value) = escape_text( iv_text = <cell>-value iv_preserve_whitespace = abap_true ).
          APPEND |<td><pre class="tableDataText"><span>{ value }</span></pre></td>| TO fragments.
        ENDIF.
      ENDLOOP.
      APPEND '</tr>' TO fragments.
    ENDLOOP.
    APPEND '</tbody></table></div></div></div>' TO fragments.
    CONCATENATE LINES OF fragments INTO rv_html.
  ENDMETHOD.

  METHOD tool_chain.
    CHECK it_rounds IS NOT INITIAL.
    rv_html = '<div class="msg msgAi toolChain">'
      && |<button type="button" data-detail-key="{ escape_text( iv_text = iv_detail_key ) }"|
      && ' aria-expanded="false" onclick="return toggleToolDetails(this)">'
      && |工具调用链（{ lines( it_rounds ) } 轮，{ iv_requests } 项）</button>|
      && '<div class="toolDetails" style="display:none" aria-hidden="true">'
      && concat_lines_of( table = it_rounds ) && '</div></div>'.
  ENDMETHOD.

  METHOD tool_round.
    rv_html = |<div class="toolRound"><div class="toolRoundTitle">第 { iv_round } 轮工具请求</div>|.
    LOOP AT is_message-tool_calls ASSIGNING FIELD-SYMBOL(<call>).
      DATA(name) = escape_text( iv_text = <call>-function-name ).
      DATA(parameters) = COND string( WHEN <call>-function-json_response IS INITIAL THEN '（参数为空）'
        ELSE <call>-function-json_response ).
      IF <call>-function-name = zcl_ai_tool_generate_file=>gc_name.
        parameters = '文件正文可在答复下方下载。'.
      ENDIF.
      " 参数中的引号、空格和换行作为原文显示，保留行首换行。
      rv_html = rv_html && |<div class="toolCall"><div class="toolCallName">{ name }</div>|
        && |<pre class="toolArgs"><span>{ escape_text( iv_text = parameters iv_preserve_whitespace = abap_true ) }</span></pre></div>|.
    ENDLOOP.
    rv_html = rv_html && '</div>'.
  ENDMETHOD.

  METHOD input_area.
    DATA(lv_mode) = COND string( WHEN is_history-draft_action = 'Q2' THEN 'Q2' ).
    DATA(lv_draft) = CONV string( '' ).
    DATA(lv_draft_attr) = CONV string( '' ).
    DATA(lv_send_disabled) = COND string( WHEN is_history-skills-mode IS NOT INITIAL OR is_history-busy = abap_true
      OR is_history-paused = abap_true OR is_history-retry_available = abap_true THEN ` disabled="disabled"` ).
    DATA(chat_mode) = COND string( WHEN is_history-deep_mode = abap_true THEN 'deep' ELSE 'normal' ).
    IF is_history-draft_prompt IS NOT INITIAL.
      " 用占位字符保护开头的换行，页面初始化时移除。
      lv_draft = ` ` && escape_text( iv_text = is_history-draft_prompt iv_line_break = '&#10;' ).
      lv_draft_attr = ' data-draft="1"'.
    ENDIF.
    rv_html =
      '<tr>'
      && '<td id="inputArea" class="inputArea" valign="top">'
      && '<form id="chatForm" method="post" action="SAPEVENT:SEND" onsubmit="return prepareSubmit();">'
      && |<input type="hidden" name="view_token" value="{ escape_text( iv_text = CONV string( is_history-view_token ) ) }">|
      && '<input type="hidden" id="quick_mode" name="quick_mode" value="' && lv_mode && '">'
      && |<input type="hidden" id="chatMode" name="chat_mode" value="{ chat_mode }">|
      && '<input type="hidden" id="chatModeRevision" name="mode_revision" value="0">'
      && '<input type="hidden" id="program_b64" name="program_b64" value="">'
      && '<input type="hidden" id="conversation_id" name="conversation_id" value="">'
      && '<input type="hidden" id="skill_value_b64" name="skill_value_b64" value="">'
      && '<input type="hidden" id="skill_etag" name="skill_etag" value="">'
      && '<div id="quickOptions" class="quickOptions" style="display:none">'
      && '<div class="quickHeading"><strong id="quickTitle"></strong>'
      && '<button type="button" class="smallButton chatReturn quickCancel" onclick="chooseQuick(&quot;&quot;)">返回普通聊天</button></div>'
      && '<label for="programName" id="programLabel">程序名</label> '
      && '<input type="text" id="programName" class="programName" maxlength="40" oninput="draftEdited();" placeholder="例如 ZLLM_CHAT" value="'
      && escape_text( iv_text = is_history-draft_program iv_line_break = '&#10;' ) && '">'
      && '</div>'
      && '<label for="prompt" id="promptLabel" class="promptLabel" style="display:none"></label>'
      && '<textarea id="prompt" class="prompt" aria-label="聊天消息" placeholder="请输入问题……" oninput="draftEdited();"'
      && lv_draft_attr && '>' && lv_draft && '</textarea>'
      && '<input type="hidden" id="prompt_b64" name="prompt_b64" value="">'
      && '<div id="chatAttachment">' && attachment( is_history ) && '</div>'
      && '<div class="buttonRow">'
      && |<button id="chatSend" class="sendButton" type="submit"{ lv_send_disabled }>发送</button>|
      && '<span id="chatRunActions" style="display:none">'
      && '<button type="button" id="chatContinue" class="smallButton" onclick="return resumeChat(&quot;RUN_CONTINUE&quot;)">继续查证</button>'
      && '<button type="button" id="chatRetry" class="smallButton" onclick="return resumeChat(&quot;RUN_RETRY&quot;)">重试上一问</button>'
      && '<button type="button" id="chatFinish" class="smallButton" onclick="return resumeChat(&quot;RUN_FINISH&quot;)">按已有证据作答</button></span>'
      && '<button type="button" id="chatImageButton" class="smallButton imageButton"'
      && ' title="可多选图片、PDF、Office 或文本，单个 2 MiB，合计 4 MiB"'
      && ' onclick="return requestDraft(&quot;IMAGE_ATTACH&quot;)">添加附件</button>'
      && '<button type="button" id="chatSkillButton" class="smallButton" onclick="return requestSkillAction(&quot;SKILL_PICK&quot;)">'
      && |本会话技能 ({ applied_skill_count( is_history-skills ) })</button>|
      && '<button type="button" class="smallButton" onclick="return requestSessionAction(&quot;NEW&quot;)">新会话</button>'
      && '<span class="status" id="chatRunStatus" role="status" aria-live="polite">' && iv_status_html && '</span>'
      && '<span id="quickError" class="quickError" role="alert"></span>'
      && '</div>'
      && '</form>'
      && '</td>'
      && '</tr>'.
  ENDMETHOD.

  METHOD attachment.
    CHECK is_history-attachments IS NOT INITIAL.
    rv_html = '<div class="imageAttachment" id="imageAttachment">'.
    LOOP AT is_history-attachments INTO DATA(file).
      DATA(index) = sy-tabix.
      rv_html = rv_html && '<div><span>' && escape_text( iv_text = file-name iv_line_break = ' ' )
        && |（{ file-size } 字节）</span>|
        && |<button type="button" onclick="return requestDraft(&quot;IMAGE_REMOVE&quot;,&quot;{ index }&quot;)">移除</button></div>|.
    ENDLOOP.
    IF is_history-image_recognized = abap_true.
      rv_html = rv_html && '<div>附件已读取，可重试发送</div>'.
    ENDIF.
    rv_html = rv_html && '</div>'.
  ENDMETHOD.

  METHOD context_panel.
    DATA: names TYPE string_table, name TYPE string, tool_html TYPE string.
    " 显示本次会话实际注册的工具，初始化失败时不会出现已就绪标记。
    SPLIT iv_registered_tools AT ',' INTO TABLE names.
    LOOP AT names INTO name.
      CONDENSE name.
      CHECK name IS NOT INITIAL.
      tool_html = tool_html && '<span class="ok">' && escape_text( iv_text = name ) && ' ✓</span><br>'.
    ENDLOOP.
    rv_html =
      '<div class="right" id="chatContext" role="complementary" aria-label="上下文" tabindex="-1">'
      && '<div class="rightInner">'
      && '<div class="contextTitle">Context</div>'
      && '<div class="card">'
      && '<div class="cardTitle">Session</div>'
      && '<div class="cardValue sessionLine">'
      && '<span class="runTime" id="chatElapsed" role="timer" aria-live="off"'
      && ' title="本次页面计时，包含排队和等待刷新时间"></span>'
      && 'Session ' && iv_session_no && '</div>'
      && '</div>'
      && '<div class="card">'
      && '<div class="cardTitle">Model</div>'
      && '<div class="cardValue">'
      && '由 AstrBot 选择'
      && '</div>'
      && '</div>'
      && '<div class="card">'
      && '<div class="cardTitle">Provider</div>'
      && '<div class="cardValue">'
      && 'AstrBot<br>192.168.30.64'
      && '</div>'
      && '</div>'
      && '<div class="card">'
      && '<div class="cardTitle">SAP System</div>'
      && '<div class="cardValue">ECC 6.0<br>BASIS 7.40 SP03</div>'
      && '</div>'
      && '<div class="card">'
      && '<div class="cardTitle">Conversation</div>'
      && '<div class="cardValue">Messages: '
      && iv_count
      && '</div>'
      && '</div>'
      && '<div class="card">'
      && '<div class="cardTitle">Status</div>'
      && '<div class="cardValue ok">'
      && iv_status_html
      && '</div>'
      && '</div>'
      && '<div class="card">'
      && '<div class="cardTitle">Connection</div>'
      && '<div class="cardValue">'
      && 'SAP<br>↓<br>AstrBot<br>↓<br>模型服务'
      && '</div>'
      && '</div>'
      && '<div class="card">'
      && '<div class="cardTitle">Features</div>'
      && '<div class="cardValue">'
      && tool_html
      && '<span class="ok">Tool Calling ✓</span><br>'
      && '<span class="ok">Session Persistence ✓</span>'
      && '</div>'
      && '</div>'
      && '</div></div>'.
  ENDMETHOD.

  METHOD escape_text.
    DATA lv_cr TYPE c LENGTH 1.
    lv_cr = cl_abap_char_utilities=>cr_lf.
    rv_html = iv_text.
    REPLACE ALL OCCURRENCES OF '&'
      IN rv_html WITH '&amp;'.
    REPLACE ALL OCCURRENCES OF '<'
      IN rv_html WITH '&lt;'.
    REPLACE ALL OCCURRENCES OF '>'
      IN rv_html WITH '&gt;'.
    REPLACE ALL OCCURRENCES OF '"'
      IN rv_html WITH '&quot;'.
    REPLACE ALL OCCURRENCES OF ''''
      IN rv_html WITH '&#39;'.
    IF iv_preserve_whitespace = abap_true.
      " 通过定长 HTML 传输行和浏览器解析后仍保留空格、制表和原始 CR/LF。
      REPLACE ALL OCCURRENCES OF ` ` IN rv_html WITH '&#32;'.
      REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>horizontal_tab IN rv_html WITH '&#9;'.
      REPLACE ALL OCCURRENCES OF lv_cr IN rv_html WITH '&#13;'.
      REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>newline IN rv_html WITH '&#10;'.
    ELSE.
      " 普通消息按原规则把 CRLF、单独 CR 或 LF 换为指定的换行形式。
      REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>cr_lf IN rv_html WITH iv_line_break.
      REPLACE ALL OCCURRENCES OF lv_cr IN rv_html WITH iv_line_break.
      REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>newline IN rv_html WITH iv_line_break.
    ENDIF.
  ENDMETHOD.

  METHOD styles.
    rv_html =
      'html,body{width:100%;height:100%;margin:0;padding:0;'
      && 'overflow:hidden;background:#eef1f5;color:#202733;'
      && 'font-family:Arial,"Microsoft YaHei",sans-serif;font-size:13px;}'
      && 'table{border-collapse:collapse;}'
      && '.chatBridge{position:absolute;left:-10000px;top:0;width:1px;height:1px;border:0;visibility:hidden;}'
      && '.fontControls{display:inline-block;white-space:nowrap;margin:2px 0 2px 8px;}'
      && '.fontControls button{font:inherit;font-size:12px;color:#263241;background:#fff;border:1px solid #b6c2d2;padding:2px 5px;cursor:pointer;}'
      && '.fontControls [aria-disabled="true"]{color:#738094;cursor:default;}'
      && '.layout{position:relative;width:100%;height:100%;overflow:hidden;}'
      && '.left,.middle,.right{position:absolute;top:0;height:100%;overflow:auto;}'
      && '.left{left:0;width:16%;background:#172235;color:#fff;}'
      && '.middle{left:16%;width:64%;background:#f5f7fa;}'
      && '.right{right:0;width:20%;background:#f3f5f8;}'
      && '.compact .middle{left:0;width:100%;}'
      && '.compact .left,.compact .right{display:none;width:78%;max-width:22em;z-index:2;height:auto;bottom:0;}'
      && '.navOpen .left,.contextOpen .right{display:block;}'
      && '.leftInner{padding:18px 14px;}'
      && '.brand{font-size:19px;font-weight:bold;margin-bottom:3px;}'
      && '.brandSub{font-size:11px;color:#a6b2c5;margin-bottom:18px;}'
      && '.section{font-size:10px;color:#93a1b7;margin:18px 3px 7px 3px;}'
      && '.menu{display:block;color:#dbe4f1;text-decoration:none;'
      && 'padding:9px 10px;margin:3px 0;}'
      && '.menuPrimary{display:block;color:#fff;text-decoration:none;'
      && 'padding:10px;margin:3px 0;background:#2a5bd7;font-weight:bold;}'
      && '.menuDanger{display:block;color:#dce5f2;text-decoration:none;'
      && 'padding:9px 10px;margin:3px 0;background:#263348;}'
      && '.menu:hover{background:#26364d;color:#fff;}'
      && '.navAction{display:block;width:100%;border:0;font:inherit;text-align:left;cursor:pointer;}'
      && '.navAction.menuPrimary{font-weight:bold;}'
      && '.navAction.menu{background:transparent;}.navAction.menu:hover{background:#26364d;}'
      && '.sessionEntry{margin:3px 0;padding:4px 7px;color:#dbe4f1;}'
      && '.sessionCurrent{background:#26364d;border-left:2px solid #8eb1fa;}'
      && '.sessionTitle{display:block;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;'
      && 'padding:3px 0;color:inherit;background:transparent;}'
      && '.navAction.sessionTitle{color:#bfdbfe;}'
      && '.sessionGroup{margin:9px 3px 3px;color:#b5c1d4;font-size:11px;}'
      && '.sessionTime{color:#a6b2c5;font-size:11px;margin:0 0 2px;}'
      && '.sessionActions button{font:inherit;font-size:11px;margin:2px 5px 2px 0;'
      && 'padding:2px 5px;color:#dbe4f1;background:#263348;border:1px solid #53627b;cursor:pointer;}'
      && '.sessionNotice{margin:4px 3px;color:#b5c1d4;font-size:12px;}'
      && '.sessionLimit{color:#ffd79d;}'
      && '.skillBox{padding:14px;background:#fff;border:1px solid #dce2e9;}'
      && '.skillBox h2{margin:0 0 10px;font-size:18px;}.skillBox h3{margin:14px 0 8px;font-size:14px;}'
      && '.skillBox p{margin:4px 0 7px;color:#4d5b70;word-wrap:break-word;}'
      && '.skillHelp{margin:8px 0;padding:8px 10px;background:#eef5ff;border-left:3px solid #537eae;}'
      && '.skillHelp p{margin:2px 0;color:#253b55;}'
      && '.skillBox button{margin:3px 7px 3px 0;cursor:pointer;}'
      && '.skillRow,.skillPreview{margin:6px 0;padding:8px;border:1px solid #dce2e9;}'
      && '.skillNotice{margin:8px 0;color:#9b321f;word-wrap:break-word;}'
      && '.skillState{padding-left:5px;color:#526d96;}'
      && '.skillMarkdown{margin:8px 0;padding:8px;background:#f3f6fa;white-space:pre-wrap;word-wrap:break-word;overflow:auto;}'
      && '.mainTable{width:100%;table-layout:fixed;}'
      && '.header{background:#fff;border-bottom:1px solid #dce2e9;vertical-align:middle;}'
      && '.headerBar{table-layout:fixed;}'
      && '.headerInfo,.headerModel{width:30%;box-sizing:border-box;}'
      && '.headerModes{width:40%;text-align:center;}'
      && '.headerInfo{padding:1em 0 1em 1.5em;}'
      && '.headerTitle{font-size:18px;font-weight:bold;color:#202733;}'
      && '.headerSub{font-size:11px;color:#778397;margin-top:3px;}'
      && '.headerModel{text-align:right;font-size:11px;color:#778397;padding-right:1.5em;}'
      && '.panelControls,.compact .modelName{display:none;}'
      && '.compact .panelControls{display:inline;white-space:nowrap;}'
      && '.panelControls button{font:inherit;font-size:12px;background:#e9edf3;color:#263241;'
      && 'border:1px solid #c6cfdb;padding:5px 7px;cursor:pointer;}'
      && '.slim .headerSub{display:none;}'
      && '.slim .headerTitle{font-size:15px;}'
      && '.slim .headerInfo,.shortView .headerInfo{padding:.5em 0 .5em .7em;}'
      && '.slim .headerModel,.shortView .headerModel{padding-right:.7em;}'
      && '.slim .headerBar,.slim .headerBar tbody,.slim .headerBar tr,.slim .headerBar td{display:block;width:auto;}'
      && '.slim .headerInfo,.slim .headerModel{text-align:center;padding:3px 6px;}'
      && '.chatCell{vertical-align:top;padding:0;}'
      " 外层只负责滚动和高度，内边距单独放在内层，避免重复计算。
      && '.chat{overflow:auto;background:#f5f7fa;}'
      && '.chatInner{padding:18px 22px;}'
      && '.historyNav{padding:5px 22px;color:#556477;font-size:12px;border-bottom:1px solid #dce2e9;}'
      && '.historyNav button{margin-right:8px;padding:2px 7px;cursor:pointer;}'
      && '.empty{text-align:center;color:#8793a5;padding:2.5em 0;}'
      && '.emptyTitle{font-size:22px;color:#59667b;font-weight:bold;margin-bottom:8px;}'
      && '.msg{margin-bottom:16px;clear:both;}'
      && '.msgUser{text-align:right;}'
      && '.msgAi{text-align:left;}'
      && '.toolChain{margin-bottom:10px;}'
      && '.toolChain button{cursor:pointer;padding:4px 8px;font-size:12px;color:#465c77;'
      && 'border:1px solid #cad5e2;border-radius:4px;background:#edf2f8;}'
      && '.toolChain button:before{content:"+";display:inline-block;width:1em;}'
      && '.toolChain button[aria-expanded="true"]:before{content:"−";}'
      && '.toolDetails{margin:6px 0 0;overflow:auto;max-height:24em;max-width:64em;}'
      && '.evidenceClaim{border-top:1px solid #dbe5ef;padding:8px 0;white-space:normal;}'
      && '.evidenceClaim:first-child{border-top:0;}'
      && '.evidenceKind{font-weight:bold;color:#174687;}'
      && '.evidenceReference{margin:5px 0 0 0;}'
      && '.evidenceReference button{font-size:.9em;}'
      && '.evidenceReference pre{margin:0;white-space:pre-wrap;word-wrap:break-word;font-size:.9em;}'
      && '.toolRound{margin:0 0 8px;border:1px solid #d8e2ee;background:#fff;}'
      && '.toolRoundTitle{padding:5px 10px;background:#edf2f8;color:#344e6b;font-weight:bold;font-size:12px;}'
      && '.toolCall{padding:7px 10px;}.toolCall+.toolCall{border-top:1px solid #e8edf3;}'
      && '.toolCallName,.toolArgs{font-family:Consolas,"Courier New",monospace;font-size:12px;}'
      && '.toolCallName{font-weight:bold;color:#263950;word-wrap:break-word;}'
      && '.toolArgs{margin:3px 0 0;color:#4c5e72;white-space:pre-wrap;word-wrap:break-word;}'
      && '.role{font-size:11px;font-weight:bold;color:#6f7c90;margin-bottom:5px;}'
      && '.bubble{display:inline-block;max-width:82%;'
      && 'padding:11px 14px;border-radius:9px;'
      && 'font-size:13px;line-height:1.55;'
      && 'word-wrap:break-word;text-align:left;}'
      && '.bubbleUser{background:#dbeafe;border:1px solid #c7dcfb;}'
      && '.pendingPrompt{white-space:pre-wrap;}'
      && '.bubbleAi{background:#fff;border:1px solid #dce2e9;}'
      && '.markdownReply{overflow:hidden;}'
      && '.replyLink{color:#175bbb;cursor:pointer;word-wrap:break-word;overflow-wrap:anywhere;}'
      && '.replyLink:after{content:"\2197";margin-left:2px;font-size:.88em;}'
      && '.replyLink:hover,.replyLink:focus{color:#0a398b;text-decoration:underline;}'
      && '.markdownReply .replyRaw{margin:0;white-space:pre-wrap;overflow:auto;}'
      && '.markdownReply h1,.markdownReply h2,.markdownReply h3,.markdownReply h4,.markdownReply h5,.markdownReply h6'
      && '{margin:.65em 0 .25em;color:#24354b;line-height:1.35;}'
      && '.markdownReply h1{font-size:1.5em;}.markdownReply h2{font-size:1.3em;}'
      && '.markdownReply h3{font-size:1.15em;}.markdownReply h4,.markdownReply h5,.markdownReply h6{font-size:1em;}'
      && '.markdownReply ul,.markdownReply ol{margin:.3em 0;padding-left:2em;}'
      && '.markdownReply code{font-family:Consolas,"Courier New",monospace;background:#edf1f5;padding:1px 3px;}'
      && '.replyCode{margin:6px 0;background:#f5f7fa;border:1px solid #d8dee8;}'
      && '.replyCodeLang{padding:3px 8px;color:#556477;border-bottom:1px solid #d8dee8;font-size:11px;}'
      && '.replyCodeBar{overflow:hidden;zoom:1;line-height:1.55;}'
      && '.replyCopy{float:right;margin-left:8px;padding:1px 6px;cursor:pointer;background:#fff;color:#35465a;border:1px solid #b6c2d2;font-size:11px;}'
      && '.replyCopyText{display:block;width:96%;margin:4px auto;font-family:Consolas,"Courier New",monospace;}'
      && '.replyCode pre{margin:0;padding:8px 10px;overflow:auto;white-space:pre;word-wrap:normal;word-break:normal;}'
      && '.replyCode pre code{padding:0;background:transparent;white-space:pre;}'
      && '.replyTableWrap{max-width:100%;overflow-x:auto;margin:6px 0;}'
      && '.replyTable{border-collapse:collapse;font-size:inherit;line-height:1.45;}'
      && '.replyTable th,.replyTable td{border:1px solid #cbd5e1;padding:5px 9px;vertical-align:top;text-align:left;}'
      && '.replyTable th{background:#edf2f7;font-weight:bold;}'
      && '.tableDataResult{display:block;max-width:100%;}'
      && '.tableDataResult .replyTableWrap{max-height:32em;overflow:auto;}'
      && '.tableDataText{margin:0;font:inherit;white-space:pre;white-space:pre-wrap;min-width:2em;max-width:32em;word-wrap:break-word;}'
      && '.tableDataNull{color:#657487;font-style:italic;}'
      && '.inputArea{background:#fff;'
      && 'border-top:1px solid #dce2e9;vertical-align:top;padding:13px 16px;}'
      && '#chatForm{margin:0;}'
      && '.prompt{width:100%;height:5.5em;'
      && 'border:1px solid #c6cfdb;padding:9px;'
      && 'box-sizing:border-box;font-family:Arial,"Microsoft YaHei",sans-serif;'
      && 'font-size:13px;color:#202733;}'
      && '.buttonRow{padding-top:8px;}'
      && '.shortView .prompt{height:3em;}'
      && '.shortView .inputArea{padding:5px 10px;}'
      && '.shortView .buttonRow{padding-top:3px;}'
      && '.shortView .empty,.slim .chatInner{padding:.8em;}'
      && '.sendButton{background:#2563eb;color:#fff;border:0;'
      && 'padding:8px 18px;font-weight:bold;}'
      && '.chatModes{display:inline-block;margin:2px 0;border:1px solid #a9b9cd;background:#f5f7fa;}'
      && '.chatModes button{padding:3px 7px;border:0;font:inherit;font-size:12px;white-space:nowrap;'
      && 'color:#344154;background:#f5f7fa;cursor:pointer;}'
      && '.chatModes button[aria-pressed="true"]{background:#174687;color:#fff;font-weight:bold;}'
      && '.chatModes button:focus{outline:2px solid #4e83d6;outline-offset:-2px;}'
      && '.smallButton{display:inline-block;background:#e9edf3;'
      && 'color:#344154;padding:8px 14px;margin-left:6px;'
      && 'border:0;font:inherit;cursor:pointer;text-decoration:none;}'
      && '.imageAttachment{margin:4px 0 0;color:#344154;font-size:12px;word-wrap:break-word;}'
      && '.imageAttachment button{margin-left:8px;background:transparent;border:0;color:#2457b8;cursor:pointer;}'
      && '.sessionLine{overflow:hidden;zoom:1;}'
      && '.runTime{float:right;margin-left:.5em;white-space:nowrap;color:#284d7e;font-variant-numeric:tabular-nums;}'
      && '.status{margin-left:12px;color:#6d788a;font-size:11px;}'
      && '.executionRecord{margin:4px 0 12px 18%;padding:6px 10px;border-left:2px solid #cbd5e1;color:#465773;'
      && 'background:#f4f7fb;font-size:12px;overflow-wrap:break-word;}'
      && '.executionStatus{font-weight:bold;}.executionSteps{margin:4px 0 0;padding-left:20px;line-height:1.5;}'
      && '.executionToggle{padding:2px 5px;border:0;background:transparent;color:#284d7e;font:inherit;cursor:pointer;}'
      && '.executionToggle:focus{outline:1px solid #2563eb;}.executionDetails{margin-top:3px;}'
      && '.quickButton{width:100%;text-align:left;border:0;background:transparent;font:inherit;cursor:pointer;}'
      && '.quickOptions{margin-bottom:6px;}.quickHeading{margin-bottom:5px;color:#203b63;}'
      && '.chatReturn{background:#1d4ed8;color:#fff;font-weight:bold;white-space:nowrap;}'
      && '.chatReturn:hover,.chatReturn:focus{background:#1e40af;}'
      && '.chatReturn:focus{outline:2px solid #17356b;outline-offset:2px;}'
      && '.quickCancel{margin-left:12px;padding:5px 12px;}'
      && '.programName{width:56%;max-width:32em;box-sizing:border-box;padding:4px 6px;border:1px solid #9eafc4;}'
      && '.promptLabel{font-size:12px;color:#394c63;margin:3px 0;}.quickError{margin-left:10px;color:#a32b32;}'
      && '.rightInner{padding:17px 14px;}'
      && '.contextTitle{font-size:17px;font-weight:bold;'
      && 'color:#263241;margin-bottom:13px;}'
      && '.card{background:#fff;border:1px solid #dce2e9;'
      && 'padding:10px 11px;margin-bottom:9px;}'
      && '.cardTitle{font-size:10px;color:#7a8798;'
      && 'margin-bottom:5px;text-transform:uppercase;}'
      && '.cardValue{font-size:12px;color:#263241;line-height:1.5;'
      && 'word-wrap:break-word;}'
      && '.ok{color:#238636;font-weight:bold;}'
      && '.muted{color:#7b8797;}'.
  ENDMETHOD.

  METHOD reply_inline_script.
    rv_html =
      " 只通过文本节点写入内容，字段符号、引号和形似 HTML 的源码均按原文显示。
      '  function putText(parent,text){'
      && '    if(text){parent.appendChild(document.createTextNode(text));}'
      && '  }'
      " 只识别回答正文中的网页。代码和转义字符仍直接写入文本节点。
      && '  function webLink(parent,label,url){'
      && '    if(/^www\./i.test(url)){url="https://"+url;}'
      && '    var match=/^https?:\/\/[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)*(?::(\d{1,5}))?(?:[/?#][^\s\x00-\x1f\x7f<>"\\]*)?$/i.exec(url);'
      && '    if(url.length>4096||!match||(match[1]&&(+match[1]<1||+match[1]>65535))){return false;}'
      " 行内文字沿用正文的字号和基线，避开旧控件的按钮内边距；网页地址仍只通过 SAPEVENT 打开。
      && '    var link=document.createElement("span");'
      && '    link.className="replyLink";link.setAttribute("role","link");link.tabIndex=0;link.title=url;'
      && '    var caption=label||url;'
      && '    if(caption.length>56&&(caption===url||"https://"+caption===url)){'
      && '      var path=url.replace(/^https?:\/\//i,"").split(/[?#]/)[0].split("/");'
      && '      caption=path[0]+(path[1]&&path[1].length<=24?"/"+path[1]:"")+"/…";'
      && '    }'
      && '    putText(link,caption);'
      && '    link.onclick=function(){'
      && '      if(!postLive("OPEN_URL",{url_b64:utf8ToBase64Url(url)})){'
      && '        labelText(field("chatRunStatus"),"无法打开链接，请重试。");'
      && '      }'
      && '      return false;'
      && '    };'
      && '    link.onkeydown=function(e){'
      && '      e=e||window.event;if(e.keyCode!==13&&e.keyCode!==32){return true;}'
      && '      if(!e.repeat){link.onclick();}return false;'
      && '    };'
      && '    parent.appendChild(link);return true;'
      && '  }'
      && '  function linkText(parent,text){'
      && '    var links=/\[([^\[\]\r\n]*)\]\(\s*<?((?:https?:\/\/|www\.)(?:[^\s<>"()]|\([^\s<>"()]*\))+)>?(?:\s+"[^"]*")?\s*\)|(?:https?:\/\/|www\.)[^\s<>"\x60，。！？；、：（）【】《》“”‘’]+/ig;'
      && '    var from=0,m,url;'
      && '    while((m=links.exec(text))!==null){'
      && '      url=m[2];'
      && '      if(!url){'
      && '        if(m.index&&/[a-z0-9_@/:.]/i.test(text.charAt(m.index-1))){continue;}'
      && '        url=m[0].replace(/[.,;:!?''\]}]+$/g,"");'
      && '        var extra=(url.match(/\)/g)||[]).length-(url.match(/\(/g)||[]).length;'
      && '        while(extra>0&&url.slice(-1)===")"){extra--;url=url.slice(0,-1);}'
      && '      }'
      && '      putText(parent,text.slice(from,m.index));'
      && '      from=m.index+(m[2]?m[0]:url).length;'
      " 单个链接不可用时保留原文，继续渲染同一条回答。
      && '      try{if(webLink(parent,m[2]?m[1]:url,url)){continue;}}catch(noLink){}'
      && '      putText(parent,text.slice(m.index,from));'
      && '    }'
      && '    putText(parent,text.slice(from));'
      && '  }'
      && '  function inline(parent,text){'
      && '    var tokens=/\\([\\*\x60])|\x60+|\*\*/g, from=0, host=parent, strong=null, m;'
      && '    while((m=tokens.exec(text))!==null){'
      && '      linkText(host,text.slice(from,m.index));'
      && '      from=tokens.lastIndex;'
      && '      if(m[1]){putText(host,m[1]);continue;}'
      && '      if(m[0]!=="**"){'
      " 反引号长度必须配对；行内代码里的星号没有格式含义。
      && '        var ends=/\x60+/g, end;'
      && '        ends.lastIndex=from;'
      && '        while((end=ends.exec(text))!==null&&end[0]!==m[0]){}'
      && '        if(!end){putText(host,m[0]);continue;}'
      && '        var code=document.createElement("code");'
      && '        putText(code,text.slice(from,end.index));'
      && '        host.appendChild(code);'
      && '        from=tokens.lastIndex=ends.lastIndex;'
      && '      }else if(strong&&m.index>0&&!/\s/.test(text.charAt(m.index-1))){'
      && '        parent.appendChild(strong);strong=null;host=parent;'
      && '      }else if(!strong&&from<text.length&&!/\s/.test(text.charAt(from))){'
      && '        strong=document.createElement("strong");host=strong;'
      && '      }else{'
      && '        putText(host,m[0]);'
      && '      }'
      && '    }'
      && '    linkText(host,text.slice(from));'
      " 单独出现的粗体标记和其后的内容按原文保留。
      && '    if(strong){'
      && '      putText(parent,"**");'
      && '      while(strong.firstChild){parent.appendChild(strong.firstChild);}'
      && '    }'
      && '  }'.
  ENDMETHOD.

  METHOD reply_table_script.
    rv_html =
      '  function cells(line){'
      && '    if(line.indexOf("|")<0||/^( {4}|\t)/.test(line)){return null;}'
      && '    var s=trim(line), out=[], value="", pipe=false, lastPipe=false;'
      && '    for(var i=0;i<s.length;i++){'
      && '      var ch=s.charAt(i), next=s.charAt(i+1);'
      && '      if(ch==="\\"&&(next==="|"||next==="\\")){value+=next;i++;lastPipe=false;}'
      && '      else if(ch==="|"){out.push(trim(value));value="";pipe=true;lastPipe=true;}'
      && '      else{value+=ch;lastPipe=false;}'
      && '    }'
      && '    if(!pipe){return null;}'
      && '    if(!lastPipe){out.push(trim(value));}'
      && '    if(s.charAt(0)==="|"){out.shift();}'
      && '    return out.length?out:null;'
      && '  }'
      && '  function alignments(line,count){'
      && '    var parts=cells(line), align=[];'
      && '    if(!parts||parts.length!==count){return null;}'
      && '    for(var i=0;i<count;i++){'
      && '      var marker=parts[i];'
      && '      if(!/^:?-+:?$/.test(marker)){return null;}'
      && '      var right=marker.charAt(marker.length-1)===":";'
      && '      align.push(right?(marker.charAt(0)===":"?"center":"right"):"left");'
      && '    }'
      && '    return align;'
      && '  }'
      && '  function addRow(section,values,align,tag){'
      && '    var tr=document.createElement("tr");'
      && '    for(var i=0;i<align.length;i++){'
      && '      var cell=document.createElement(tag);'
      && '      if(tag==="th"){cell.setAttribute("scope","col");}'
      && '      cell.style.textAlign=align[i];'
      && '      inline(cell,values[i]||"");'
      && '      tr.appendChild(cell);'
      && '    }'
      && '    section.appendChild(tr);'
      && '  }'
      && '  function addTable(parent,lines,i,head,align){'
      && '    var wrap=document.createElement("div"), table=document.createElement("table");'
      && '    var thead=document.createElement("thead"), tbody=document.createElement("tbody");'
      && '    wrap.className="replyTableWrap";table.className="replyTable";'
      && '    addRow(thead,head,align,"th");i+=2;'
      && '    while(i<lines.length&&!fenceStart(lines[i])&&!heading(lines[i])&&!itemStart(lines[i])){'
      && '      var row=cells(lines[i]);'
      && '      if(!row||row.length>align.length){break;}'
      && '      addRow(tbody,row,align,"td");i++;'
      && '    }'
      && '    table.appendChild(thead);table.appendChild(tbody);wrap.appendChild(table);parent.appendChild(wrap);'
      && '    return i;'
      && '  }'.
  ENDMETHOD.

  METHOD reply_markdown_script.
    rv_html =
      'function renderReplyMarkdown(history){'
      && '  function trim(s){return s.replace(/^\s+|\s+$/g,"");}'
      && reply_inline_script( )
      && reply_table_script( )
      && '  function fenceStart(s){return /^ {0,3}(\x60{3,}|~{3,})(.*)$/.exec(s);}'
      && '  function heading(s){return /^ {0,3}(#{1,6})(?:[ \t]+(.*)|$)/.exec(s);}'
      && '  function itemStart(s){return /^( *)([-+*]|\d{1,9}[.)])[ \t]+(.*)$/.exec(s);}'
      && '  function addCopy(bar,block,rawCode){'
      && '    var button=document.createElement("button"), label=document.createTextNode("复制"), fallback, timer;'
      && '    button.className="replyCopy";button.title="复制本代码块";button.appendChild(label);'
      && '    function copied(){'
      && '      if(fallback){block.removeChild(fallback);fallback=null;button.focus();}'
      && '      label.nodeValue="已复制";window.clearTimeout(timer);'
      && '      timer=window.setTimeout(function(){label.nodeValue="复制";},1800);'
      && '    }'
      && '    function selectPlainText(){'
      && '      window.clearTimeout(timer);'
      && '      if(!fallback){'
      && '        fallback=document.createElement("textarea");fallback.className="replyCopyText";'
      && '        fallback.setAttribute("aria-label","原始代码");fallback.readOnly=true;fallback.rows=5;'
      && '        fallback.value=rawCode;block.appendChild(fallback);'
      && '      }'
      && '      fallback.focus();fallback.select();label.nodeValue="按 Ctrl+C";'
      && '    }'
      && '    button.onclick=function(){'
      && '      try{'
      && '        if(window.clipboardData&&window.clipboardData.setData("Text",rawCode)){copied();return false;}'
      && '        var clipboard=window.navigator.clipboard;'
      && '        if(clipboard&&clipboard.writeText){clipboard.writeText(rawCode).then(copied,selectPlainText);return false;}'
      && '      }catch(e){}'
      && '      selectPlainText();return false;'
      && '    };'
      && '    if(bar.firstChild){bar.insertBefore(button,bar.firstChild);}else{bar.appendChild(button);}'
      && '  }'
      " 先消费整段围栏，再处理其余块。源码的缩进、空行、竖线与星号都按原样输出。
      && '  function addFence(parent,lines,i,open){'
      && '    var marker=open[1], begin=++i;'
      && '    while(i<lines.length){'
      && '      var close=fenceStart(lines[i]);'
      && '      if(close&&close[1].charAt(0)===marker.charAt(0)&&close[1].length>=marker.length&&!trim(close[2])){break;}'
      && '      i++;'
      && '    }'
      " 在生成显示节点前保存代码。复制直接使用 Windows 换行的纯文本。
      && '    var rawCode=lines.slice(begin,i).join("\r\n");'
      && '    if(i>begin&&i<lines.length){rawCode+="\r\n";}'
      && '    var block=document.createElement("div"), pre=document.createElement("pre"), code=document.createElement("code");'
      && '    block.className="replyCode";'
      && '    var language=/^([a-z0-9_#+.-]{1,32})(?:\s|$)/i.exec(trim(open[2]));'
      && '    if(language||rawCode){'
      && '      var bar=document.createElement("div");bar.className="replyCodeLang"+(rawCode?" replyCodeBar":"");'
      && '      if(language){putText(bar,language[1]);}'
      && '      if(rawCode){addCopy(bar,block,rawCode);}'
      && '      block.appendChild(bar);'
      && '    }'
      " 旧版 MSHTML 会把文本节点中的 LF 显示在同一行。每个真实行界显式放一个 BR。
      && '    for(var n=begin;n<i;n++){'
      && '      putText(code,lines[n]);'
      && '      if(n+1<i||i<lines.length){code.appendChild(document.createElement("br"));}'
      && '    }'
      && '    pre.appendChild(code);block.appendChild(pre);parent.appendChild(block);'
      && '    return i<lines.length?i+1:i;'
      && '  }'
      " 用缩进确定同级和子级列表，并保留有序列表的起始编号。
      && '  function addList(parent,lines,i){'
      && '    var levels=[];'
      && '    while(i<lines.length){'
      && '      var m=itemStart(lines[i]);'
      && '      if(!m){break;}'
      && '      var indent=m[1].length, tag=/^\d/.test(m[2])?"ol":"ul";'
      && '      while(levels.length&&levels[levels.length-1].indent>indent){levels.pop();}'
      && '      var top=levels[levels.length-1];'
      && '      if(top&&top.indent===indent&&top.tag!==tag){levels.pop();top=levels[levels.length-1];}'
      && '      if(!top||top.indent<indent){'
      && '        var list=document.createElement(tag);'
      && '        if(tag==="ol"){list.start=parseInt(m[2],10);}'
      && '        (top?top.list.lastChild:parent).appendChild(list);'
      && '        top={indent:indent,tag:tag,list:list};levels.push(top);'
      && '      }'
      && '      var li=document.createElement("li");inline(li,m[3]);top.list.appendChild(li);i++;'
      && '    }'
      && '    return i;'
      && '  }'
      && '  function renderBubble(bubble){'
      && '    var text=[], child;'
      " 新页面从预格式化原文读取；旧气泡的文本和 BR 也可继续读取。
      && '    var source=bubble, raw=bubble.firstChild;'
      && '    if(raw&&raw.nodeName==="PRE"&&raw.className==="replyRaw"&&raw.firstChild){source=raw.firstChild;}'
      && '    for(child=source.firstChild;child;child=child.nextSibling){'
      && '      if(child.nodeType===3){text.push(child.nodeValue);}'
      && '      else if(child.nodeName==="BR"){text.push("\n");}'
      && '      else{return;}'
      && '    }'
      " 输入来自已转义的助手正文。已排版过的气泡在上面的节点检查处直接返回。
      " 旧版 JScript 用正则 split 时会丢失空行。统一换行符后按字符串拆分。
      && '    var lines=text.join("").split(/\r\n|\r|\n/), i=0, plain=null;'
      && '    var lines=text.join("").replace(/\r\n?/g,"\n").split("\n"), i=0, plain=null;'
      && '    var result=document.createDocumentFragment();'
      && '    while(i<lines.length){'
      && '      var line=lines[i], fence=fenceStart(line);'
      && '      if(fence){plain=null;i=addFence(result,lines,i,fence);continue;}'
      && '      var head=cells(line), align=head&&i+1<lines.length&&alignments(lines[i+1],head.length);'
      && '      if(align){plain=null;i=addTable(result,lines,i,head,align);continue;}'
      && '      var title=heading(line);'
      && '      if(title){'
      && '        var h=document.createElement("h"+title[1].length);'
      && '        inline(h,(title[2]||"").replace(/[ \t]+#+[ \t]*$/,""));'
      && '        result.appendChild(h);plain=null;i++;continue;'
      && '      }'
      && '      var item=itemStart(line);'
      && '      if(item&&item[1].length<=3){plain=null;i=addList(result,lines,i);continue;}'
      && '      if(!plain){plain=document.createElement("div");result.appendChild(plain);}'
      && '      else{plain.appendChild(document.createElement("br"));}'
      && '      inline(plain,line);i++;'
      && '    }'
      && '    while(bubble.firstChild){bubble.removeChild(bubble.firstChild);}'
      && '    bubble.appendChild(result);'
      && '  }'
      && '  var divs=history.getElementsByTagName("div");'
      && '  for(var i=0;i<divs.length;i++){'
      && '    if((" "+divs[i].className+" ").indexOf(" markdownReply ")>=0){renderBubble(divs[i]);}'
      && '  }'
      && '}'.
  ENDMETHOD.

  METHOD composer_script.
    " 切换模式只影响当前文档。保留草稿和程序名，最终由原生表单发出一次 POST。
    rv_html =
      'function field(id){return document.getElementById(id);}'
      && 'function labelText(el,s){while(el.firstChild){el.removeChild(el.firstChild);}el.appendChild(document.createTextNode(s));}'
      && 'function chooseQuick(mode,focusComposer){'
      && '  if(mode!==""&&mode!=="Q2"){return;}'
      && '  var p=field("prompt"),label=field("promptLabel"),desc="补充说明（可选）";'
      && '  field("quick_mode").value=mode;field("quickOptions").style.display=mode?"block":"none";'
      && '  labelText(field("quickTitle"),mode?"分析程序":"");labelText(field("quickError"),"");'
      && '  labelText(field("programLabel"),"程序名（必填）");'
      && '  field("programName").setAttribute("aria-required",mode?"true":"false");'
      && '  label.style.display=mode?"block":"none";labelText(label,mode?desc:"");'
      && '  p.setAttribute("aria-label",mode?desc:"聊天消息");'
      && '  p.setAttribute("placeholder",mode?"可填写行号、方法或关注点":"请输入问题……");'
      && '  if(typeof closeChatPanels==="function"){closeChatPanels();}fitChat();'
      && '  if(focusComposer!==false){(mode?field("programName"):p).focus();}'
      && '}'
      && 'function requestSessionAction(action,button){'
      && '  var id=button?button.getAttribute("data-session-id"):"", question="";'
      && '  if(button&&!(action==="CLEAR"&&id==="")&&!/^[0-9A-Fa-f]{32}$/.test(id)){return false;}'
      && '  var draft=field("prompt").value||field("programName").value||field("imageAttachment");'
      && '  if(action==="SESSION_DELETE"){'
      && '    if(!button){return false;}'
      && '    var title=button.getAttribute("data-session-title");'
      && '    question=title?"删除会话「"+title+"」？":"删除这条已保存的会话？";'
      && '    if(draft&&button.getAttribute("data-session-current")==="1"){question+=" 当前未发送的内容也会清除。";}'
      && '  }else if(action==="SESSION_DISCARD"){'
      && '    question="舍弃本次未保存的会话记录？";'
      && '  }else if(action==="CLEAR"){'
      && '    question="清空当前对话？";if(draft){question+=" 当前未发送的内容也会清除。";}'
      && '  }else if(draft&&(action==="SESSION_OPEN"||action==="NEW")){'
      && '    question="切换会话后，当前未发送的内容会清除。继续吗？";'
      && '  }'
      && '  if(question&&!window.confirm(question)){return false;}'
      && '  return requestDraft(action,id);'
      && '}'
      && 'function skillEditorDirty(){var save=field("skillConfirmSave");if(save){save.disabled=true;}}'
      && 'function requestReuseAction(action,button){'
      && '  if(action==="REUSE_DIALOG_RETRY"){'
      && '    var focus=field("reuseFocus"),encoded=field("skill_value_b64");'
      && '    if(!focus||!/\S/.test(focus.value)){return false;}'
      && '    encoded.value=utf8ToBase64Url(focus.value);'
      && '    try{return requestDraft(action);}finally{encoded.value="";}'
      && '  }'
      && '  if(action==="REUSE_REVIEW"){'
      && '    var tool=field("reviewTool"),request=field("reviewRequest"),operation=field("reviewOperation");'
      && '    if(!tool.value||!request.value||!window.confirm("确认提交这项审批操作？")){return false;}'
      && '    var value=field("skill_value_b64"),tag=field("skill_etag");'
      && '    value.value=utf8ToBase64Url(JSON.stringify({id:request.value,name:tool.value,action:operation.value,tester:field("reviewTester").value,evidence:field("reviewEvidence").value}));'
      && '    tag.value=tool.options[tool.selectedIndex].getAttribute("data-tag")||"";'
      && '    try{return requestDraft(action);}finally{value.value="";tag.value="";}'
      && '  }'
      && '  return requestSkillAction(action,button);'
      && '}'
      && 'function requestSkillAction(action,button){'
      && '  var payload=button?button.getAttribute("data-skill-id")||"":"";'
      && '  var tag=button?button.getAttribute("data-skill-etag")||"":"";'
      && '  if(action==="SKILL_FILTER"){'
      && '    var scope=field("skillScope"),state=field("skillState"),owner=field("skillOwner"),word=field("skillKeyword");'
      && '    payload=[scope.value,state?state.value:"",scope.value==="P"&&owner?owner.value:"",word.value].join("\n");'
      && '  }'
      && '  if(action==="SKILL_REVIEW"){'
      && '    var editor=field("skillEditor");'
      && '    if(!editor||!/\S/.test(editor.value)){return false;}payload=editor.value;'
      && '  }'
      && '  if(action==="SKILL_DELETE"||action==="SKILL_DISABLE"||action==="SKILL_DEPLOY_A"'
      && '    ||action==="SKILL_DEPLOY_M"||action==="SKILL_REVOKE"){'
      && '    if(!button||!payload){return false;}var title=button.getAttribute("data-skill-title")||payload;'
      && '    var deployed=button.getAttribute("data-skill-deployed");'
      && '    var label=action==="SKILL_DELETE"?"卸载":action==="SKILL_DISABLE"?"停用":action==="SKILL_REVOKE"?"撤回全员部署":'
      && '      action==="SKILL_DEPLOY_A"?"全员部署，每问使用":"全员部署，按场景使用";'
      && '    if((action!=="SKILL_DISABLE"||deployed)&&!window.confirm(label+"「"+title+"」？")){return false;}'
      && '  }'
      && '  if(action==="SKILL_APPLY"){'
      && '    var list=field("skillSelection"),selected=[];if(!list){return false;}'
      && '    var inputs=list.getElementsByTagName("input");'
      && '    for(var i=0;i<inputs.length;i++){if(inputs[i].type==="checkbox"&&inputs[i].checked){selected.push(inputs[i].value);}}'
      && '    payload=selected.join(",");'
      && '  }'
      && '  var encoded=field("skill_value_b64"),etag=field("skill_etag");'
      && '  if(!encoded||!etag){return false;}'
      && '  encoded.value=utf8ToBase64Url(payload);etag.value=tag;'
      && '  try{return requestDraft(action);}finally{encoded.value="";etag.value="";}'
      && '}'
      && 'function requestDraft(action,id){'
      && '  var form=field("chatForm");if(!form||liveBusy||livePaused||liveRetry){return false;}'
      && '  var conversation=field("conversation_id");conversation.value=id||"";'
      && '  field("program_b64").value=utf8ToBase64Url(field("programName").value);'
      && '  field("prompt_b64").value=utf8ToBase64Url(field("prompt").value);'
      && '  form.action="SAPEVENT:"+action;'
      && '  try{form.submit();}finally{form.action="SAPEVENT:SEND";conversation.value="";}return false;'
      && '}'
      && 'function toggleToolDetails(button){'
      && '  var details=button.parentNode.getElementsByTagName("div")[0];if(!details){return false;}'
      && '  var open=button.getAttribute("aria-expanded")!=="true";'
      && '  details.style.display=open?"block":"none";'
      && '  details.setAttribute("aria-hidden",open?"false":"true");'
      && '  button.setAttribute("aria-expanded",open?"true":"false");return false;'
      && '}'
      && 'function inputError(el,text){labelText(field("quickError"),text);fitChat();el.focus();return false;}'
      && 'function prepareSubmit(){'
      && '  var p=field("prompt"),hidden=field("prompt_b64");if(!p||!hidden){return false;}'
      && '  if(field("skillHeading")||liveBusy||livePaused||liveRetry){return false;}'
      && '  var mode=field("quick_mode").value,pr=field("programName"),name=pr.value.replace(/^\s+|\s+$/g,"").toUpperCase();'
      && '  field("program_b64").value="";hidden.value="";labelText(field("quickError"),"");'
      && '  if(mode&&!name){return inputError(pr,"请输入程序名。");}'
      && '  if(mode&&name&&(name.length>40||/\s/.test(name))){return inputError(pr,"程序名最多 40 个字符，不能含空白。");}'
      && '  if(!mode&&!/\S/.test(p.value)&&!field("imageAttachment"))'
      && '    {return inputError(p,"请输入消息，或添加附件。");}'
      && '  if(mode){field("program_b64").value=utf8ToBase64Url(name);}'
      && '  hidden.value=utf8ToBase64Url(p.value);'
      && '  if(!liveViewToken){return true;}return beginChat("SEND",{quick_mode:mode,program_b64:field("program_b64").value,'
      && '    prompt_b64:hidden.value,chat_mode:field("chatMode").value,'
      && '    mode_revision:field("chatModeRevision").value});'
      && '}'.
  ENDMETHOD.

  METHOD font_steps.
    rt_steps = VALUE #( ( 85 ) ( 100 ) ( 115 ) ( 130 ) ( 150 ) ( 175 ) ( 200 ) ( 250 ) ).
  ENDMETHOD.

  METHOD font_styles.
    " 从页面静态样式取得像素字号。首次绘制和后续切换都使用同一组规则。
    DATA(rules) = VALUE string_table( ).
    SPLIT iv_styles AT '}' INTO TABLE rules.
    DATA separator TYPE string.
    DATA pixel_text TYPE string.
    DATA scaled_pixels TYPE p LENGTH 5 DECIMALS 2.
    DATA(steps) = font_steps( ).
    LOOP AT rules INTO DATA(rule).
      SPLIT rule AT '{' INTO DATA(selector_list) DATA(properties).
      FIND REGEX '(^|;)font-size:([0-9]+)px(;|$)' IN properties SUBMATCHES separator pixel_text.
      CHECK sy-subrc = 0.
      DATA(selectors) = VALUE string_table( ).
      SPLIT selector_list AT ',' INTO TABLE selectors.
      LOOP AT steps INTO DATA(scale).
        DATA(root) = |html.fontScale{ scale }|.
        scaled_pixels = CONV i( pixel_text ) * scale / 100.
        LOOP AT selectors INTO DATA(selector).
          DATA(scoped) = COND string( WHEN selector = 'html' THEN root ELSE |{ root } { selector }| ).
          DATA(font_pixels) = |{ scaled_pixels NUMBER = RAW }px|.
          rv_css = rv_css && |{ scoped }\{font-size:{ font_pixels };|
            && |font-size:calc({ font_pixels } * var(--chat-host-font-factor,1));\}|.
        ENDLOOP.
      ENDLOOP.
    ENDLOOP.
  ENDMETHOD.

  METHOD font_script.
    DATA(steps) = font_steps( ).
    DATA(labels) = VALUE string_table( ).
    LOOP AT steps INTO DATA(step).
      APPEND |{ step }| TO labels.
    ENDLOOP.
    rv_html =
      |var liveFontSteps=[{ concat_lines_of( table = labels sep = ',' ) }],liveFont=100;|
      && 'var hostFontReference=0,hostFontMonitor="",hostFontUntil=0,hostFontFactor=1;'
      && 'function hostPixelRatio(){var ratio=Number(window.devicePixelRatio);return isFinite(ratio)&&ratio>0?ratio:0;}'
      && 'function hostMonitor(){var s=window.screen;return s?s.availLeft+","+s.availTop:"";}'
      && 'function applyHostFontFactor(factor){'
      && '  if(Math.abs(factor-hostFontFactor)<0.001){return false;}'
      && '  document.documentElement.style.setProperty("--chat-host-font-factor",String(factor));hostFontFactor=factor;return true;'
      && '}'
      " 只在提交和后台回执期间补偿同一显示器上可观测到的控件缩放下降。
      && 'function syncHostFontScale(){'
      && '  if(!hostFontReference){return false;}var actual=hostPixelRatio();if(!actual){return false;}'
      && '  var monitor=hostMonitor();if(monitor!==hostFontMonitor){'
      && '    hostFontMonitor=monitor;hostFontReference=actual;hostFontUntil=0;return applyHostFontFactor(1);'
      && '  }'
      && '  var drop=hostFontReference/actual;'
      && '  if(drop<1.025||drop>2){return applyHostFontFactor(1);}'
      && '  if(hostFontFactor===1&&!liveBusy&&new Date().getTime()>hostFontUntil){return false;}'
      && '  return applyHostFontFactor(drop);'
      && '}'
      && 'function watchHostFontScale(){'
      && '  if(!window.CSS||!window.CSS.supports||!window.CSS.supports("--chat-host-font-factor","1")){return;}'
      && '  syncHostFontScale();if(hostFontFactor===1){hostFontReference=hostPixelRatio();hostFontMonitor=hostMonitor();}'
      && '  hostFontUntil=new Date().getTime()+3000;'
      && '  window.setTimeout(function(){if(syncHostFontScale()){fitChat();}},0);'
      && '}'
      && 'function releaseHostFontScale(e){'
      && '  if(!e.ctrlKey||!(e.type==="wheel"||/^[+=\-0]$/.test(e.key||""))){return;}'
      && '  hostFontReference=0;hostFontUntil=0;if(hostFontFactor!==1){applyHostFontFactor(1);}'
      && '}'
      && 'function keepDraftFocus(){var active=document.activeElement;return active!==field("prompt")&&active!==field("programName");}'
      && 'function zoomIndex(scale){for(var i=0;i<liveFontSteps.length;i++){if(liveFontSteps[i]===scale){return i;}}return -1;}'
      && 'function showFont(scale){'
      && '  var index=zoomIndex(scale);if(index<0){scale=100;index=zoomIndex(scale);}liveFont=scale;'
      && '  var root=document.documentElement,cssClass="fontScale"+scale;'
      && '  if(root.className!==cssClass){root.className=cssClass;}'
      && '  labelText(field("fontScale"),scale+"%");'
      && '  field("fontDecrease").setAttribute("aria-disabled",index===0?"true":"false");'
      && '  field("fontIncrease").setAttribute("aria-disabled",index===liveFontSteps.length-1?"true":"false");fitChat();'
      && '}'
      && 'function adjustFont(step){'
      && '  var index=step===0?zoomIndex(100):zoomIndex(liveFont)+step;'
      && '  if(index<0||index>=liveFontSteps.length){return false;}'
      && '  if(liveFontSteps[index]===liveFont){return false;}'
      && '  showFont(liveFontSteps[index]);postLive("FONT_SCALE",{font_scale:String(liveFont)});return false;'
      && '}'.
  ENDMETHOD.

  METHOD live_script.
    rv_html =
      'var liveViewToken="",liveTicket="",liveBusy=false,livePaused=false,liveRetry=false,liveRevision=0;'
      && 'var livePollTimer=null,pendingRunPatch=null,pendingDraft=null,draftVersion=0;'
      && 'var pendingQuestion="";'
      && 'var composerQuietUntil=0,composerInIme=false;'
      " 不用轮询次数估算时间，输入法、失焦或忙碌时也能计时。重新接入只计本页等待。
      && 'var runStarted=null,runTimer=null,runSeconds=null,viewerFocusSeen=false;'
      && 'function showElapsed(){'
      && '  if(runStarted!==null){runSeconds=Math.max(0,Math.floor((new Date().getTime()-runStarted)/1000));}'
      && '  var node=field("chatElapsed");if(!node||runSeconds===null){return;}'
      && '  var seconds=runSeconds,minutes=Math.floor(seconds/60);'
      && '  labelText(node,(minutes<10?"0":"")+minutes+":"+(seconds%60<10?"0":"")+(seconds%60));'
      && '}'
      && 'function startElapsed(){'
      && '  if(runTimer!==null){window.clearInterval(runTimer);}'
      && '  runStarted=new Date().getTime();showElapsed();'
      && '  runTimer=window.setInterval(showElapsed,1000);'
      && '}'
      && 'function stopElapsed(){'
      && '  if(runTimer!==null){window.clearInterval(runTimer);runTimer=null;showElapsed();runStarted=null;}'
      && '}'
      " 聊天页失焦时避免 SAPEVENT 往返重置 SAP 命令框。无焦点接口或从未取得焦点的接回页仍能轮询。
      && 'function viewerActive(){'
      && '  try{if(!document.hasFocus){return true;}if(document.hasFocus()){viewerFocusSeen=true;return true;}}'
      && '  catch(e){return true;}return !viewerFocusSeen;'
      && '}'
      && 'function composerActivity(e){'
      && '  e=e||window.event;'
      && '  if(e&&e.type==="compositionstart"){composerInIme=true;}'
      && '  if(e&&(e.type==="compositionend"||e.type==="blur")){composerInIme=false;}'
      && '  var delay=e&&e.keyCode===229?1400:850;'
      && '  composerQuietUntil=Math.max(composerQuietUntil,new Date().getTime()+delay);'
      && '}'
      && 'function draftEdited(){draftVersion++;composerActivity();}'
      && 'function watchComposer(node){'
      && '  var events=["keydown","keyup","mousedown","cut","paste","blur"];'
      && '  if(node.addEventListener){events.push("compositionstart","compositionend");}'
      && '  for(var i=0;i<events.length;i++){'
      && '    if(node.addEventListener){node.addEventListener(events[i],composerActivity,false);}'
      && '    else if(node.attachEvent){node.attachEvent("on"+events[i],composerActivity);}'
      && '  }'
      && '}'
      && 'function composerDelay(){'
      && '  return composerInIme?250:Math.max(0,composerQuietUntil-new Date().getTime());'
      && '}'
      " SAPEVENT 会经过 GUI 的 PAI/PBO。编辑时延后轮询和已到达的页面更新，保护输入法和光标。
      && 'function scheduleLivePoll(delay){'
      && '  if(livePollTimer===null&&(liveBusy||pendingRunPatch)){livePollTimer=window.setTimeout(pollLive,delay);}'
      && '}'
      && 'function pollLive(){'
      && '  livePollTimer=null;'
      && '  var delay=composerDelay();if(delay>0){scheduleLivePoll(delay);return;}'
      && '  if(pendingRunPatch){var packet=pendingRunPatch;pendingRunPatch=null;applyRunPatch(packet);}'
      && '  else if(liveBusy&&viewerActive()){postLive("RUN_POLL");}'
      && '  scheduleLivePoll(950);'
      && '}'
      && 'function postLive(action,data){'
      && '  if(!liveViewToken){return false;}'
      && '  var form=document.createElement("form");form.method="post";form.action="SAPEVENT:"+action;'
      && '  form.target=action==="OPEN_URL"?"chatLinkFrame":action==="FONT_SCALE"?"chatFontFrame":action==="CHAT_MODE"?"chatModeFrame":"chatEventFrame";form.className="chatBridge";'
      && '  data=data||{};data.view_token=liveViewToken;data.send_ticket=liveTicket;'
      && '  for(var name in data){if(Object.prototype.hasOwnProperty.call(data,name)){'
      && '    var input=document.createElement("input");input.type="hidden";input.name=name;input.value=data[name];form.appendChild(input);'
      && '  }}document.body.appendChild(form);'
      && '  if(action!=="FONT_SCALE"&&action!=="CHAT_MODE"&&action!=="OPEN_URL"){watchHostFontScale();}'
      && '  var posted=false;try{form.submit();posted=true;}catch(e){}'
      && '  window.setTimeout(function(){if(form.parentNode){form.parentNode.removeChild(form);}},0);return posted;'
      && '}'
      && 'function downloadChatFile(button){'
      && '  var id=button.getAttribute("data-file-id")||"";'
      && '  if(!/^[0-9A-F]{32}$/.test(id)||!postLive("FILE_DOWNLOAD",{file_id:id})){'
      && '    labelText(field("chatRunStatus"),"无法打开文件下载，请重试。");'
      && '  }return false;'
      && '}'
      " 发送时携带当前模式及版本号。切换不重载输入区。
      && 'function selectChatMode(mode){'
      && '  var choice=field("chatMode"),revision=field("chatModeRevision");'
      && '  if(!choice||!revision||mode===choice.value){return false;}'
      && '  var next=String(Number(revision.value)+1);'
      && '  if(liveViewToken&&!postLive("CHAT_MODE",{chat_mode:mode,mode_revision:next})){'
      && '    labelText(field("quickError"),"无法保存问答设置，请重试。");return false;'
      && '  }'
      && '  revision.value=next;choice.value=mode;'
      && '  field("chatNormal").setAttribute("aria-pressed",mode==="normal"?"true":"false");'
      && '  field("chatDeep").setAttribute("aria-pressed",mode==="deep"?"true":"false");'
      && '  fitChat();return false;'
      && '}'
      && 'function updateRunControls(){'
      && '  field("chatSend").disabled=liveBusy||livePaused||liveRetry||!!field("skillHeading");'
      && '  field("chatRunActions").style.display=!liveBusy&&(livePaused||liveRetry)?"inline":"none";'
      && '  field("chatContinue").style.display=livePaused?"inline":"none";'
      && '  field("chatRetry").style.display=liveRetry?"inline":"none";'
      && '  labelText(field("chatFinish"),livePaused?"按已有证据作答":"放弃重试");'
      && '  if(!liveBusy&&livePollTimer!==null){window.clearTimeout(livePollTimer);livePollTimer=null;}'
      && '  scheduleLivePoll(950);'
      && '}'
      " 发送时直接在页面显示原始问题。正式历史回执替换这条临时气泡，不写入后台会话。
      && 'function showPendingQuestion(){'
      && '  var history=field("chatHistory"),inner=history.firstChild,empty=field("chatEmpty");'
      && '  if(!pendingQuestion||!inner||field("chatPendingQuestion")){return;}'
      && '  var message=document.createElement("div"),role=document.createElement("div"),bubble=document.createElement("div");'
      && '  message.id="chatPendingQuestion";message.className="msg msgUser";role.className="role";'
      && '  bubble.className="bubble bubbleUser pendingPrompt";labelText(role,"YOU");labelText(bubble,pendingQuestion);'
      && '  message.appendChild(role);message.appendChild(bubble);'
      && '  if(empty){empty.style.display="none";}inner.appendChild(message);'
      && '}'
      && 'function clearPendingQuestion(){'
      && '  pendingQuestion="";var message=field("chatPendingQuestion"),empty=field("chatEmpty");'
      && '  if(message){message.parentNode.removeChild(message);}if(empty){empty.style.display="";}'
      && '}'
      && 'function updateRunProgress(html){'
      && '  var box=field("chatLiveRun"),history=field("chatHistory");'
      && '  if(!html){if(box){box.parentNode.removeChild(box);}return;}'
      && '  if(!history){return;}'
      && '  var bottom=history.scrollHeight-history.scrollTop-history.clientHeight<20;'
      && '  if(!box){'
      && '    var question=field("chatPendingQuestion");'
      && '    if(!question){var nodes=history.getElementsByTagName("div");'
      && '      for(var i=nodes.length-1;i>=0;i--){if(nodes[i].getAttribute("data-question")==="1"){question=nodes[i];break;}}}'
      && '    if(!question){return;}'
      && '    box=document.createElement("div");box.id="chatLiveRun";question.parentNode.insertBefore(box,question.nextSibling);'
      && '  }'
      && '  if(box.zaiProgressHtml===html){return;}'
      && '  box.innerHTML=html;box.zaiProgressHtml=html;'
      && '  if(bottom){history.scrollTop=history.scrollHeight;}'
      && '}'
      && 'function beginChat(action,data){'
      && '  if(liveBusy||!liveTicket){return false;}var prompt=field("prompt");'
      && '  viewerActive();'
      && '  if(action==="SEND"){'
      && '    pendingDraft={ticket:liveTicket,prompt:prompt.value,program:field("programName").value,mode:field("quick_mode").value,version:draftVersion};'
      && '  }'
      && '  if(!postLive(action,data)){pendingDraft=null;labelText(field("chatRunStatus"),"无法发起请求，请重试。");return false;}'
      && '  if(action!=="RUN_FINISH"||!liveRetry){startElapsed();}'
      && '  liveBusy=true;labelText(field("chatRunStatus"),action==="SEND"?"正在提交问题……":"正在处理……");'
      && '  if(action==="SEND"){'
      && '    var parts=[],title=field("quickTitle");'
      && '    if(pendingDraft.mode){parts.push((title.textContent||title.innerText)+(pendingDraft.program?" "+pendingDraft.program:""));}'
      && '    if(/\S/.test(pendingDraft.prompt)){parts.push(pendingDraft.prompt);}'
      && '    if(field("imageAttachment")){parts.push("已添加附件");}'
      && '    pendingQuestion=parts.join("\n");'
      && '    prompt.value="";field("programName").value="";chooseQuick("",false);'
      && '    field("prompt_b64").value="";field("program_b64").value="";prompt.focus();'
      && '    showPendingQuestion();updateRunProgress("<div class=executionRecord>正在提交问题……</div>");'
      && '    var history=field("chatHistory");history.scrollTop=history.scrollHeight;'
      && '  }updateRunControls();return false;'
      && '}'
      && 'function resumeChat(action){'
      && '  if(!(livePaused&&(action==="RUN_CONTINUE"||action==="RUN_FINISH"))&&'
      && '     !(liveRetry&&(action==="RUN_RETRY"||action==="RUN_FINISH"))){return false;}'
      && '  return beginChat(action);'
      && '}'
      && 'function decodeLive(encoded){'
      && '  if(!encoded){return "";}var bytes="";'
      && '  if(window.atob){bytes=window.atob(encoded);}else{'
      && '    var alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=",parts=[];'
      && '    for(var i=0;i<encoded.length;i+=4){'
      && '      var a=alphabet.indexOf(encoded.charAt(i)),b=alphabet.indexOf(encoded.charAt(i+1));'
      && '      var c=alphabet.indexOf(encoded.charAt(i+2)),d=alphabet.indexOf(encoded.charAt(i+3));'
      && '      parts.push(String.fromCharCode((a<<2)|(b>>4)));'
      && '      if(c<64){parts.push(String.fromCharCode(((b&15)<<4)|(c>>2)));}'
      && '      if(d<64){parts.push(String.fromCharCode(((c&3)<<6)|d));}'
      && '    }bytes=parts.join("");'
      && '  }return decodeURIComponent(escape(bytes));'
      && '}'
      && 'function replacePanel(id,html){'
      && '  if(!html){return;}var staging=document.createElement("div"),target=field(id);staging.innerHTML=html;'
      && '  var incoming=staging.firstChild;if(incoming&&target){var scroll=target.scrollTop;target.innerHTML=incoming.innerHTML;target.scrollTop=scroll;}'
      && '}'
      && 'function replaceHistory(page,pager,html,keepPending){'
      && '  var h=field("chatHistory"),scroll=h.scrollTop,bottom=h.scrollHeight-scroll-h.clientHeight<20;'
      && '  var detail=h.getElementsByTagName("button"),open={},focusKey="";'
      && '  for(var i=0;i<detail.length;i++){var key=detail[i].getAttribute("data-detail-key");if(key){'
      && '    if(detail[i].getAttribute("aria-expanded")==="true"){open["$"+key]=true;}'
      && '    if(document.activeElement===detail[i]){focusKey=key;}'
      && '  }}field("chatPager").innerHTML=pager;h.setAttribute("data-history-page",page);'
      && '  h.innerHTML="<div class=chatInner>"+html+"</div>";'
      && '  if(keepPending){showPendingQuestion();}'
      && '  if(typeof renderReplyMarkdown==="function"){renderReplyMarkdown(h);}'
      && '  detail=h.getElementsByTagName("button");for(var j=0;j<detail.length;j++){'
      && '    var current=detail[j].getAttribute("data-detail-key");if(current&&open["$"+current]){toggleToolDetails(detail[j]);}'
      && '    if(focusKey&&focusKey===current&&viewerActive()){detail[j].focus();}'
      && '  }fitChat();h.scrollTop=bottom?h.scrollHeight:scroll;'
      && '}'
      && 'function receiveZaiPatch(data,source){'
      && '  var frame=field("chatUpdateFrame");'
      && '  if(!frame||source!==frame.contentWindow||typeof data!=="string"||data.indexOf("ZAI|")!==0){return;}'
      && '  var packet=data.split("|");if(packet[1]!==liveViewToken){return;}'
      && '  var revision=Number(packet[2]),kind=packet[3];'
      && '  if(kind==="FONT"){if(!liveBusy){labelText(field("chatRunStatus"),decodeLive(packet[8]));}return;}'
      && '  if(!(revision>liveRevision)||(kind!=="STATUS"&&kind!=="RESULT")){return;}'
      && '  if(pendingRunPatch&&revision<=Number(pendingRunPatch[2])){return;}'
      && '  if(packet[4]==="0"){stopElapsed();}'
      && '  if(kind==="STATUS"&&liveBusy&&packet[4]==="1"){updateRunProgress(decodeLive(packet[17]));}'
      && '  var delay=composerDelay();'
      && '  if(delay>0){pendingRunPatch=packet;scheduleLivePoll(delay);return;}'
      && '  pendingRunPatch=null;applyRunPatch(packet);'
      && '}'
      && 'function applyRunPatch(packet){'
      && '  var revision=Number(packet[2]),kind=packet[3];'
      && '  try{'
      && '    var status=decodeLive(packet[8]);'
      && '    if(kind==="RESULT"){'
      && '      replaceHistory(packet[10],decodeLive(packet[11]),decodeLive(packet[12]),packet[6]==="1"&&packet[7]===liveTicket);'
      && '      replacePanel("chatNav",decodeLive(packet[13]));'
      && '      replacePanel("chatContext",decodeLive(packet[14]));showElapsed();'
      && '      field("chatAttachment").innerHTML=decodeLive(packet[15]);'
      && '      labelText(field("chatSkillButton"),"本会话技能 ("+Number(packet[16])+")");'
      && '    }'
      && '    liveRevision=revision;liveBusy=packet[4]==="1";livePaused=packet[5]==="1";liveRetry=packet[6]==="1";liveTicket=packet[7];'
      && '    var unchanged=field("prompt").value===""&&field("programName").value===""&&field("quick_mode").value==="";'
      && '    if(unchanged&&pendingDraft&&!liveBusy&&!livePaused&&!liveRetry&&liveTicket===pendingDraft.ticket&&draftVersion===pendingDraft.version){'
      && '      field("prompt").value=pendingDraft.prompt;field("programName").value=pendingDraft.program;chooseQuick(pendingDraft.mode,false);'
      && '    }'
      && '    if(!liveBusy&&!livePaused&&!liveRetry){clearPendingQuestion();}'
      && '    updateRunProgress(decodeLive(packet[17]));'
      && '    pendingDraft=null;labelText(field("chatRunStatus"),status);updateRunControls();fitChat();'
      && '  }catch(e){labelText(field("chatRunStatus"),"页面更新失败。请在会话记录中查看结果。");}'
      && '}'
      && 'function initLiveChat(){'
      && '  liveViewToken=document.body.getAttribute("data-view-token")||"";liveTicket=document.body.getAttribute("data-send-ticket")||"";'
      && '  liveBusy=document.body.getAttribute("data-busy")==="X";livePaused=document.body.getAttribute("data-paused")==="X";'
      && '  liveRetry=document.body.getAttribute("data-retry")==="X";'
      && '  if(liveBusy){viewerActive();startElapsed();}'
      && '  watchComposer(field("prompt"));watchComposer(field("programName"));'
      && '  var incoming=function(e){e=e||window.event;receiveZaiPatch(e.data,e.source);};'
      && '  if(window.addEventListener){window.addEventListener("message",incoming,false);'
      && '    window.addEventListener("keydown",releaseHostFontScale,false);window.addEventListener("wheel",releaseHostFontScale,false);}'
      && '  else if(window.attachEvent){window.attachEvent("onmessage",incoming);}'
      && '  showFont(Number(document.body.getAttribute("data-font-scale")));updateRunControls();'
      && '}'.
  ENDMETHOD.

  METHOD client_script.
    " 两个独立的 script 标签：先加载表单和布局，再加载助手正文排版。
    " 这样即使第二个脚本解析失败，中文 POST 和窗口大小调整仍可使用。
    rv_html =
      '<script type="text/javascript">'
      && 'function utf8ToBase64Url(s){'
      && 'var x=unescape(encodeURIComponent(s));'
      && 'var t="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=";'
      && 'var out="",i=0,c1,c2,c3,e1,e2,e3,e4;'
      && 'while(i<x.length){'
      && 'c1=x.charCodeAt(i++);'
      && 'c2=x.charCodeAt(i++);'
      && 'c3=x.charCodeAt(i++);'
      && 'e1=c1>>2;'
      && 'e2=((c1&3)<<4)|(c2>>4);'
      && 'e3=((c2&15)<<2)|(c3>>6);'
      && 'e4=c3&63;'
      && 'if(isNaN(c2)){e3=64;e4=64;}'
      && 'else if(isNaN(c3)){e4=64;}'
      && 'out+=t.charAt(e1)+t.charAt(e2)+t.charAt(e3)+t.charAt(e4);'
      && '}'
      && 'return out.replace(/\+/g,"-").replace(/\//g,"_").replace(/=+$/g,"");'
      && '}'
      && 'var chatPanel="",chatPanelButton=null,chatFitting=false;'
      && 'function closeChatPanels(restoreFocus){'
      && '  if(!chatPanel){return;}'
      && '  var button=chatPanelButton;chatPanel="";chatPanelButton=null;fitChat();'
      && '  if(restoreFocus===true&&button){button.focus();}'
      && '}'
      && 'function toggleChatPanel(button){'
      && '  var id=button.getAttribute("aria-controls");'
      && '  if(chatPanel===id){closeChatPanels(true);return;}'
      && '  chatPanel=id;chatPanelButton=button;fitChat();'
      && '  if(chatPanel){document.getElementById(chatPanel).focus();}'
      && '}'
      && 'function chatPanelKey(e){'
      && '  e=e||window.event;'
      && '  if(chatPanel&&e&&e.keyCode===27){'
      && '    closeChatPanels(true);if(e.preventDefault){e.preventDefault();}e.returnValue=false;'
      && '  }'
      && '}'
      " 按控件实际视口测量。主区在极矮窗口允许滚动，以便仍能到达发送按钮。
      && 'function fitChat(){'
      && '  syncHostFontScale();'
      && '  var h=document.getElementById("chatHistory"), input=document.getElementById("inputArea");'
      && '  var layout=document.getElementById("chatLayout"), main=document.getElementById("chatMain");'
      && '  var root=document.compatMode==="CSS1Compat"?document.documentElement:document.body;'
      && '  if(chatFitting||!h||!input||!layout||!main||!root||!root.clientHeight||!root.clientWidth){return;}'
      && '  chatFitting=true;try{'
      && '    var w=root.clientWidth,ht=root.clientHeight,compact=w<900;'
      && '    var atEnd=h.scrollHeight-h.scrollTop-h.clientHeight<=2;'
      && '    if(!compact){chatPanel="";chatPanelButton=null;}'
      && '    var cls="layout"+(compact?" compact":"")+(w<540?" slim":"")+(ht<480?" shortView":"");'
      && '    if(chatPanel){cls+=chatPanel==="chatNav"?" navOpen":" contextOpen";}'
      && '    if(layout.className!==cls){layout.className=cls;}'
      " MSHTML 7 不支持 textarea 的 border-box，按表单内宽扣除输入框两侧的边框及内边距。
      && '    if(document.documentMode&&document.documentMode<8){'
      && '      var p=document.getElementById("prompt"),bounds=document.getElementById("chatForm").getBoundingClientRect();'
      && '      var s=p.currentStyle,extra=parseInt(s.paddingLeft,10)+parseInt(s.paddingRight,10)'
      && '        +parseInt(s.borderLeftWidth,10)+parseInt(s.borderRightWidth,10);'
      && '      var pw=Math.max(1,Math.floor(bounds.right-bounds.left-extra))+"px";if(p.style.width!==pw){p.style.width=pw;}'
      && '    }'
      && '    var top=Math.round(h.getBoundingClientRect().top-main.getBoundingClientRect().top+main.scrollTop);'
      && '    var remaining=ht-top-input.offsetHeight, size=Math.max(32,remaining-1)+"px";'
      && '    if(h.style.height!==size){h.style.height=size;}'
      && '    var ids=["chatNav","chatContext"],buttons=["navToggle","contextToggle"];'
      && '    for(var i=0;i<ids.length;i++){'
      && '      var pane=document.getElementById(ids[i]),button=document.getElementById(buttons[i]);'
      && '      var offset=compact?top+"px":"",bottom=compact&&remaining>=80?input.offsetHeight+"px":"";'
      && '      if(pane.style.top!==offset){pane.style.top=offset;}'
      && '      if(pane.style.bottom!==bottom){pane.style.bottom=bottom;}'
      && '      button.setAttribute("aria-expanded",!compact||chatPanel===ids[i]?"true":"false");'
      && '    }'
      && '    if(atEnd){h.scrollTop=h.scrollHeight;}'
      && '  }finally{chatFitting=false;}'
      && '}'
      && 'function initChat(){'
      && '  var prompt=field("prompt"),mode=field("quick_mode");'
      && '  if(prompt&&prompt.getAttribute("data-draft")==="1"){prompt.value=prompt.value.substring(1);prompt.setAttribute("data-draft","0");}'
      && '  if(mode&&mode.value){chooseQuick(mode.value,false);}'
      && '  initLiveChat();'
      && '  fitChat();'
      && '  var h=document.getElementById("chatHistory");'
      && '  if(!h){return;}'
      && '  try{'
      && '    if(typeof renderReplyMarkdown==="function"){renderReplyMarkdown(h);}'
      && '  }finally{fitChat();h.scrollTop=Number(h.getAttribute("data-history-page"))>0?0:h.scrollHeight;window.setTimeout(fitChat,0);}'
      && '}'
      && composer_script( )
      && live_script( )
      && font_script( )
      && '</script>'
      && '<script type="text/javascript">'
      && reply_markdown_script( )
      && '</script>'.
  ENDMETHOD.

ENDCLASS.
