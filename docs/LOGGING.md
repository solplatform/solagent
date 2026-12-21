# SolAgent Logging Guide

## Overview

SolAgent is a Flutter client that communicates with LLM providers (GigaChat, OpenAI, OpenRouter, etc.), remote servers via SSH, and a backend API. Logging is essential for debugging the agent loop, SSH connections, OAuth flows, and LLM API calls.

**How logging works in SolAgent:**
- All logs go to **stdout** via `print()` or `debugPrint()`.
- Logs are visible in the terminal when running `flutter run -d linux` (or any platform).
- No `developer.log` is used in the application code — only `print`/`debugPrint` for terminal visibility.

**Why it matters:**
- **Agent debugging:** The agent runs in a loop (up to `maxIterations`), calling tools and LLM. Logs show each iteration, tool calls, and LLM responses.
- **SSH debugging:** Connection, authentication, and host key verification logs help diagnose connectivity issues.
- **LLM debugging:** Request/response logging (URL, body, status code) helps diagnose API errors.
- **OAuth debugging:** GigaChat OAuth token requests and model fetch logs help diagnose authentication issues.

---

## Logging Methods

| Method | Module | Output | Visible in `flutter run` terminal? |
|--------|--------|--------|-----------------------------------|
| `print()` | `dart:core` | stdout, unbuffered | **Yes** |
| `debugPrint()` | `package:flutter/foundation.dart` | stdout, throttled (1/sec in release) | **Yes** |
| `developer.log()` | `dart:developer` | Dart VM Service | **No** (only in DevTools/IDE) |

### Recommendation

- **Use `print()` or `debugPrint()`** for all debugging logs — they are visible in the terminal.
- **Use `debugPrint()`** for high-frequency logs (throttled in release mode).
- **Avoid `developer.log()`** unless you specifically need DevTools filtering. It is **NOT visible** in plain `flutter run` terminal.

---

## Log Prefixes

Every log entry uses a `[ServiceName]` prefix for easy filtering (e.g., `grep '\[Agent\]'`).

### Real prefixes from the codebase

| Prefix | File(s) | What it logs |
|--------|---------|-------------|
| `[ChatNotifier]` | `lib/features/chat/chat_provider.dart` | Constructor, LOAD/SAVE history, chatId |
| `[ChatService]` | `lib/features/chat/chat_service.dart` | POST URL, messages count, tools, body, LLM status, response length/preview |
| `[LlmModelsService]` | `lib/services/llm_models_service.dart` | fetchModels start (providerId, apiKeyLen), preset info, DioException, stack trace |
| `[Settings]` | `lib/features/settings/settings_screen.dart` | Profile save (toJson, apiKey), errors with stack trace |
| `[Agent]` | `lib/tools/agent_provider.dart` | Iteration loop, LLM call, tool_calls, tool results, history, loop breaker, max iterations |
| `[SSH]` | `lib/ssh/ssh_client_service.dart` | Host key fingerprint, host key mismatch, connection close errors |

### Prefixes without a bracket prefix

| File | Method | What it logs |
|------|--------|-------------|
| `lib/ssh/key_storage.dart` | `debugPrint()` | base64 decode OK/error, roundtrip mismatch |
| `lib/ssh/host_key_store.dart` | `debugPrint()` | Warning: failed to save/read/delete host key |
| `lib/ssh/ssh_bootstrap_service.dart` | `debugPrint()` | (none — uses callback) |
| `lib/ssh/device_id_manager.dart` | `debugPrint()` | No hardware ID, generating fallback |
| `lib/features/settings/settings_provider.dart` | `debugPrint()` | Error loading settings, connection test failed |

> **TODO:** Some files use `debugPrint()` without a `[Prefix]` bracket. Consider adding consistent prefixes to:
> - `lib/ssh/key_storage.dart` → `[KeyStorage]`
> - `lib/ssh/host_key_store.dart` → `[HostKeyStore]`
> - `lib/ssh/device_id_manager.dart` → `[DeviceId]`
> - `lib/features/settings/settings_provider.dart` → `[SettingsProvider]`

---

## Adding Logs to New Code

### Guidelines

1. **Use `print()` or `debugPrint()` with a `[ServiceName]` prefix:**
   ```dart
   print('[MyService] Starting operation: param=$param');
   ```

2. **Log entry and exit of key methods:**
   ```dart
   Future<void> doSomething() async {
     print('[MyService] doSomething START');
     // ... logic
     print('[MyService] doSomething DONE');
   }
   ```

3. **Log errors in catch blocks with stack trace:**
   ```dart
   try {
     await someApiCall();
   } catch (e, st) {
     print('[MyService] ERROR: $e');
     print('[MyService] Stack trace: $st');
     rethrow;
   }
   ```

4. **Log method parameters for debugging:**
   ```dart
   print('[MyService] fetchModels START: providerId=$providerId, apiKeyLen=${apiKey.length}');
   ```

5. **Truncate long outputs:**
   ```dart
   final preview = response.length > 500 ? response.substring(0, 500) : response;
   print('[ChatService] LLM response (first 500): $preview');
   ```

---

## Debugging "Logs Not Visible"

If logs don't appear in the terminal after `flutter run`, check:

### 1. Is it `print()`/`debugPrint()` or `developer.log()`?

`developer.log()` goes to the Dart VM Service, **NOT to the terminal**. It is only visible in DevTools or an IDE with Dart support.

```dart
// ❌ NOT visible in terminal
import 'dart:developer';
developer.log('message');

// ✅ Visible in terminal
print('[MyService] message');
debugPrint('[MyService] message');
```

### 2. Is the method actually called?

Add a `print()` at the very start of the method to confirm it is reached:

```dart
static Future<List<String>> fetchModels({...}) async {
  print('[LlmModelsService] fetchModels START: providerId=$providerId');
  // ... rest of method
}
```

### 3. Is try/catch swallowing the error without logging?

Many catch blocks show a `SnackBar` but don't log to stdout:

```dart
// ❌ No terminal log
} catch (e) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
}

// ✅ Terminal log + SnackBar
} catch (e) {
  print('[Settings] fetchModels ERROR: $e');
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
}
```

### 4. Is the log level filtered?

- `debugPrint()` is throttled to 1 message/second in release mode.
- `print()` is always visible.
- Run with `flutter run --verbose` for more output.

---

## Real Examples from the Project

### Example 1: LlmModelsService.fetchModels

**File:** `lib/services/llm_models_service.dart`

```dart
static Future<List<String>> fetchModels({
  required String providerId,
  required String apiKey,
}) async {
  print('[LlmModelsService] fetchModels START: providerId=$providerId, apiKeyLen=${apiKey.length}');

  final preset = builtInPresets.firstWhere(
    (p) => p.id == providerId,
    orElse: () => builtInPresets.first,
  );
  print('[LlmModelsService] preset: ${preset.displayName}, baseUrl=${preset.baseUrl}, modelsEndpoint=${preset.modelsEndpoint}');

  // ... fetch logic
} on DioException catch (e) {
  print('[LlmModelsService] DioException: ${e.type} statusCode=${e.response?.statusCode} message=${e.message}');
  _throwFriendlyError(e, preset.baseUrl);
  rethrow;
} catch (e, st) {
  print('[LlmModelsService] Unexpected error: $e');
  print('[LlmModelsService] Stack trace: $st');
  rethrow;
}
```

### Example 2: ChatService.sendMessage

**File:** `lib/features/chat/chat_service.dart`

```dart
debugPrint('[ChatService] POST $url');
debugPrint('[ChatService] messages: ${messages.length}');
debugPrint('[ChatService] tools: ${tools?.length ?? 0}');
debugPrint('[ChatService] body (no token): ${_toJsonPretty(body)}');
// ... POST request
debugPrint('[ChatService] LLM status: ${response.statusCode}');
debugPrint('[ChatService] LLM response length: ${(response.data?.toString() ?? '').length}');
if (response.data != null) {
  final respStr = response.data.toString();
  debugPrint('[ChatService] LLM response (first 500): ${respStr.length > 500 ? respStr.substring(0, 500) : respStr}');
}
```

### Example 3: Agent Iteration Loop

**File:** `lib/tools/agent_provider.dart`

```dart
debugPrint('\n========== ITERATION $iteration / $maxIterations ==========');
debugPrint('[Agent] Messages in history: ${messages.length}');
// ... LLM call
debugPrint('[Agent] LLM call failed: $e');
// ... tool calls
debugPrint('[Agent] hasToolCalls: ${response.hasToolCalls}');
debugPrint('[Agent] answer: ${response.answer.substring(0, response.answer.length > 100 ? 100 : response.answer.length)}');
debugPrint('[Agent] tool_calls count: ${response.toolCalls.length}');
debugPrint('[Agent]   tool_call: id=${tc.id}, name=${tc.name}, args=$tc.arguments');
// ... tool execution
debugPrint('[Agent] Adding to history: role=assistant, function_call={id=$toolCallId, name=${toolCall.name}}');
debugPrint('[Agent] Adding to history: role=function, name=${toolCall.name}, content=${toolExecResult.output.substring(0, toolExecResult.output.length > 80 ? 80 : toolExecResult.output.length)}');
// ... loop
debugPrint('[Agent] Continuing loop — LLM will see tool results');
debugPrint('[Agent] No more tool_calls — returning final answer');
debugPrint('\n!!! MAX ITERATIONS REACHED ($maxIterations) — LOOP DETECTED !!!');
debugPrint('[Agent] Final messages in history: ${messages.length}');
```

### Example 4: SSH Host Key Verification

**File:** `lib/ssh/ssh_client_service.dart`

```dart
debugPrint(
  'SSH host key: $type fingerprint=$fingerprintSha256 host=${profile.host}:${profile.port}',
);
// ... key mismatch
debugPrint(
  'Host key changed: expected=$savedFingerprint, got=$fingerprintSha256',
);
```

### Example 5: Settings Profile Save

**File:** `lib/features/settings/settings_screen.dart`

```dart
print('[Settings] Saving profile: ${newProfile.toJson()}');
await store.save(newProfile);
print('[Settings] Profile saved, saving API key...');
await store.saveApiKey(newProfile.id, apiKey);
print('[Settings] API key saved, closing dialog');
// ... error
print('[Settings] ERROR saving profile: $e');
print('[Settings] Stack trace: $st');
```

---

## OAuth GigaChat Logging

GigaChat uses a two-step OAuth flow:

### Step 1: OAuth Token (POST)

**Endpoint:** `POST https://ngw.devices.sberbank.ru:9443/api/v2/oauth`
**Auth:** `Basic base64(clientId:clientSecret)`
**Body:** `scope=GIGACHAT_API_PERS`

Logged via:
- `[LlmModelsService]` — when fetching models (calls `GigachatAuthService.getGigaChatToken`)
- `[ChatService]` — when sending messages (calls `_getGigaChatToken`)

### Step 2: Models Fetch (GET)

**Endpoint:** `GET https://api.giga.chat/v1/models`
**Auth:** `Bearer <token>`

Logged via `[LlmModelsService]`:
```
[LlmModelsService] fetchModels START: providerId=gigachat, apiKeyLen=45
[LlmModelsService] preset: GigaChat (Sber), baseUrl=https://api.giga.chat/v1, modelsEndpoint=/models
[LlmModelsService] DioException: connectionTimeout statusCode=null message=...
```

---

## What NOT to Log

### Secrets

- **Never log `apiKey`, `clientSecret`, `privateKey`, or `accessToken` in full.**
- Log only length or masked value:

```dart
// ✅ Safe
print('[LlmModelsService] fetchModels START: providerId=$providerId, apiKeyLen=${apiKey.length}');

// ❌ NEVER
print('[LlmModelsService] apiKey=$apiKey');
print('[Settings] clientSecret=$clientSecret');
```

### Full file contents

- Log length or preview, not full content:

```dart
// ✅ Safe
debugPrint('[ChatService] LLM response (first 500): ${respStr.length > 500 ? respStr.substring(0, 500) : respStr}');

// ❌ NEVER
debugPrint('[ChatService] full response: $respStr');
```

### PII (Personally Identifiable Information)

- Avoid logging full email addresses, phone numbers, or personal data.
- Log only what is needed for debugging (e.g., user ID, not full profile).
