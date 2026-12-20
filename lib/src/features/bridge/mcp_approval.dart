import 'package:flutter/material.dart';
import 'package:openkey/src/src.dart';

enum McpApprovalKind { connect, environment, envFile }

class McpApprovalRequest {
  const McpApprovalRequest({
    required this.kind,
    this.clientName,
    this.environment,
    this.path,
    this.secretNames = const [],
  });

  final McpApprovalKind kind;
  final String? clientName;
  final String? environment;
  final String? path;
  final List<String> secretNames;
}

/// Test hook. When set, the desktop prompt is skipped.
@visibleForTesting
Future<bool> Function(McpApprovalRequest request)? mcpApprovalOverride;

Future<bool> showMcpApprovalPrompt(McpApprovalRequest request) async {
  final override = mcpApprovalOverride;
  if (override != null) return override(request);

  final context = AppRouter.rootNavigatorKey.currentContext;
  if (context == null || !context.mounted) return false;

  final approved = await showMEDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      final s = dialogContext.s;
      final scheme = Theme.of(dialogContext).colorScheme;
      final title = switch (request.kind) {
        McpApprovalKind.connect => s.mcpApproveConnectTitle,
        McpApprovalKind.environment => s.mcpApproveEnvironmentTitle,
        McpApprovalKind.envFile => s.mcpApproveEnvFileTitle,
      };
      final body = switch (request.kind) {
        McpApprovalKind.connect => s.mcpApproveConnectBody,
        McpApprovalKind.environment =>
          s.mcpApproveEnvironmentBody(request.environment ?? ''),
        McpApprovalKind.envFile => s.mcpApproveEnvFileBody(
            request.environment ?? '',
            request.path ?? '',
          ),
      };
      return MEDialog(
        icon: Icon(Icons.smart_toy_outlined, color: scheme.primary),
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(body),
            if ((request.clientName ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('${s.mcpClient}: ${request.clientName}'),
            ],
            if (request.secretNames.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(s.mcpSecretNames),
              const SizedBox(height: 4),
              Text(request.secretNames.join(', ')),
            ],
            const SizedBox(height: 12),
            Text(
              s.mcpNeverReturnsSecrets,
              style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
        actions: [
          MEButton.text(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(s.mcpDeny),
          ),
          MEButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(s.mcpApprove),
          ),
        ],
      );
    },
  );
  return approved == true;
}
