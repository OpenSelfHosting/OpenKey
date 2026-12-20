import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:openkey/dependency_injection.dart';
import 'package:openkey/src/src.dart';

class McpSheet extends StatelessWidget {
  const McpSheet({super.key});

  static bool get isSupported =>
      !kIsWeb &&
      (Platform.isAndroid ||
          Platform.isLinux ||
          Platform.isMacOS ||
          Platform.isWindows);

  Future<void> show(BuildContext context) {
    return showMEBottomSheet<void>(
      context: context,
      builder: (_) => this,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = context.s;
    return BlocBuilder<SettingsCubit, SettingsState>(
      builder: (context, settings) {
        final host = sl<NativeMessagingHost>();
        final unlocked = host.mcpBridgeAuthToken != null;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.mcpTitle,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  s.mcpSheetSubtitle,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.mcpEnable),
                  subtitle: Text(s.mcpEnableSubtitle),
                  value: settings.mcpEnabled,
                  onChanged: (value) async {
                    await context.read<SettingsCubit>().setMcpEnabled(value);
                    await host.syncMcpAccess();
                  },
                ),
                const SizedBox(height: 8),
                MEBanner(
                  color: scheme.tertiaryContainer,
                  icon: Icon(
                    Icons.shield_outlined,
                    color: scheme.onTertiaryContainer,
                  ),
                  content: Text(
                    s.mcpNeverReturnsSecrets,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.onTertiaryContainer,
                        ),
                  ),
                ),
                const SizedBox(height: 16),
                _McpCommandBlock(
                  label: s.mcpInstall,
                  command: _mcpInstallCommand(),
                ),
                const SizedBox(height: 12),
                _McpCommandBlock(
                  label: s.mcpConfigure,
                  command: _mcpClientConfig(),
                ),
                if (!settings.mcpEnabled || !unlocked) ...[
                  const SizedBox(height: 12),
                  MEBanner(
                    color: scheme.secondaryContainer,
                    icon: Icon(
                      Icons.info_outline_rounded,
                      color: scheme.onSecondaryContainer,
                    ),
                    content: Text(
                      s.mcpUnavailable,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: scheme.onSecondaryContainer,
                          ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _McpCommandBlock extends StatelessWidget {
  const _McpCommandBlock({required this.label, required this.command});

  final String label;
  final String command;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Material(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SelectableText(
                    command,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontFamily: 'monospace',
                        ),
                  ),
                ),
                IconButton(
                  tooltip: MaterialLocalizations.of(context).copyButtonLabel,
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: command));
                  },
                  icon: const Icon(Icons.copy_rounded),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

String _mcpInstallCommand() {
  if (Platform.isAndroid) {
    return 'pkg install nodejs\nnpm install -g openkey-mcp';
  }
  if (Platform.isWindows) {
    return 'winget install OpenJS.NodeJS.LTS\nnpm install -g openkey-mcp';
  }
  if (Platform.isMacOS) {
    return 'brew install node\nnpm install -g openkey-mcp';
  }
  return 'npm install -g openkey-mcp';
}

String _mcpClientConfig() {
  return '''
{
  "mcpServers": {
    "openkey": {
      "command": "openkey-mcp"
    }
  }
}''';
}
