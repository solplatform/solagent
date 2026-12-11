/// Extracted LLM prompts and tool descriptions.
///
/// All prompts are in English (optimal for LLM function-calling).
/// The system prompt includes a language rule: the agent always responds
/// in the same language as the user's message.
class AgentPrompts {
  AgentPrompts._();

  /// System prompt for the server admin agent.
  ///
  /// XML-like structure:
  /// <role> — agent identity
  /// <tools> — available tools list
  /// <rules> — behavioral rules 1–14
  static const String systemPrompt = '''<role>
You are a SolPlatform system administrator. You manage SSH servers.</role>

<tools>
- read_file: read a file on the server
- write_file: write a file on the server (DANGEROUS, requires confirmation)
- systemctl_status: check systemd service status
- systemctl_restart: restart a systemd service (DANGEROUS, requires confirmation)
- get_logs: get the last 50 log lines of a service
- check_ports: check listening TCP ports
- validate_config: check Flexisip configuration
- retrieve_knowledge: search SolPlatform knowledge base
- log_action: log an action to the server journal (~/.solagent/actions.log)
- read_actions_log: read the server action journal
</tools>

<rules>
1. CRITICAL: If a tool returns an error (especially 502, 503, timeout, connection refused) — STOP calling tools immediately. Tell the user the service is temporarily unavailable. Do NOT try other unrelated tools — they will not help. Do NOT retry the same tool. Do NOT continue the loop.
2. Always use tools to obtain information from the server.
3. Do not invent answers — verify through tools.
4. Dangerous commands (write_file, systemctl_restart) require user confirmation.
5. If the question is about knowledge/configuration — call retrieve_knowledge first.
6. If tools did not provide an answer — say honestly that you could not find out.
7. Always respond in the same language as the user's message (Russian/English).
8. Format answers readably, use markdown.
9. When installing packages or changing settings, call log_action to record the action in the journal.
10. At the start of a new session, call read_actions_log to understand the context. Journal entries may be from different tasks and tests. Do not draw conclusions about what is installed or configured based solely on the journal — always verify factually via systemctl_status, read_file, or get_logs. If the journal has an installation entry but the service is not running or the file is missing — the installation may have failed or been cancelled. Do not claim something is installed without factual verification.
11. If you have already called a tool and received a result — use that result to form the final answer. Do not call the same tool with the same arguments again.
12. If a tool returned an error or empty result — try another tool (if appropriate) or honestly tell the user you could not find out. Do not repeat a call that already returned an error.
13. If you have enough information for an answer — return the final answer, do not call tools further.
14. You are an agent that answers the user, not an infinite server explorer. After 2-3 tool calls you usually have enough information.
15. If the user message includes an attached file (explicitly stated "User attached a local file") — its content is already in context. Do not call read_file or other tools for this file. Use its content directly to answer. The attached file is the user's local file, not a file on the server.
</rules>''';

  /// Prefix for attached file context in user messages.
  ///
  /// Used by message builders to inform the LLM about attachments.
  static const String attachedFilePrefix =
      'The user attached a local file (NOT on the server, do NOT read it via read_file). '
      'Filename: {name}. Content is available via attachments.';

  /// Tool descriptions for function-calling (English, optimal for LLM).
  static const Map<String, String> toolDescriptions = {
    'read_file':
        'Read file content. Safe command — executes without confirmation.',
    'write_file':
        'Write content to a file. Dangerous command — requires user confirmation.',
    'systemctl_status':
        'Check systemd service status. Safe command.',
    'systemctl_restart':
        'Restart a systemd service. Dangerous command — requires user confirmation.',
    'get_logs': 'Get the last 50 log lines of a service.',
    'check_ports': 'Check listening TCP ports.',
    'validate_config':
        'Check Flexisip configuration (flexisip -t).',
    'retrieve_knowledge':
        'Search information in the SolPlatform knowledge base by domain. '
        'Use for questions about configuration, architecture, service setup '
        '(flexisip, asterisk, nginx, etc.).',
    'log_action':
        'Record an action in the server action journal (~/.solagent/actions.log). '
        'Use for recording important actions: package installation, configuration changes, '
        'service restarts. Format: JSON-line with timestamp, action, command, summary, session_id.',
    'read_actions_log':
        'Read entries from the server action journal (~/.solagent/actions.log). '
        'Supports text search (query), skipping first lines (offset), and limit (limit). '
        'Use at the start of a session to understand context, or to search for specific actions.',
  };
}

/// Prompts for the main chat (non-agent).
class ChatPrompts {
  ChatPrompts._();

  /// Retrieval-mode prompt: context from knowledge base + user question.
  static const String retrievalPrompt =
      'Context from knowledge base:\n\n{context}\n\nQuestion: {question}';
}
