import 'package:flutter/material.dart';
import 'package:teachers_aid/data/sync_service.dart';

/// Small indicator showing online/offline/syncing status.
/// Listens to [syncService] and updates automatically.
class ConnectivityIndicator extends StatelessWidget {
  const ConnectivityIndicator({super.key, this.size = 8, this.showLabel = false});

  final double size;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: syncService,
      builder: (context, _) {
        final status = syncService.connectivityStatus;
        final Color color;
        final IconData icon;
        final String label;

        switch (status) {
          case ConnectivityStatus.online:
            color = Colors.green;
            icon = Icons.wifi_rounded;
            label = 'Online';
          case ConnectivityStatus.syncing:
            color = Colors.orange;
            icon = Icons.sync_rounded;
            label = 'Syncing';
          case ConnectivityStatus.offline:
            color = Colors.red;
            icon = Icons.wifi_off_rounded;
            label = 'Offline';
          case ConnectivityStatus.unknown:
            color = Colors.grey;
            icon = Icons.help_rounded;
            label = 'Unknown';
        }

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: size, color: color),
            if (showLabel) ...[
              const SizedBox(width: 4),
              Text(label, style: TextStyle(fontSize: size * 1.2, color: color, fontWeight: FontWeight.w500)),
            ],
          ],
        );
      },
    );
  }
}

/// Compact version for AppBar trailing — just a colored dot with tooltip.
class ConnectivityDot extends StatelessWidget {
  const ConnectivityDot({super.key, this.tooltip});

  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: syncService,
      builder: (context, _) {
        final status = syncService.connectivityStatus;
        final Color color;
        final String defaultTooltip;

        switch (status) {
          case ConnectivityStatus.online:
            color = Colors.green;
            defaultTooltip = 'Online — connected to server';
          case ConnectivityStatus.syncing:
            color = Colors.orange;
            defaultTooltip = 'Syncing with server...';
          case ConnectivityStatus.offline:
            color = Colors.red;
            defaultTooltip = 'Offline — cannot reach server';
          case ConnectivityStatus.unknown:
            color = Colors.grey;
            defaultTooltip = 'Connection status unknown';
        }

        return Tooltip(
          message: tooltip ?? defaultTooltip,
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        );
      },
    );
  }
}