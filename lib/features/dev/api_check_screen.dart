import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../app/env.dart';
import '../../core/api/api_exception.dart';
import '../../core/auth/auth_api.dart';
import '../../core/socket/socket_service.dart';

/// Debug-only: proves the core works against the real API — an authenticated
/// REST call and a socket.io handshake. Day 2's "done when".
class ApiCheckScreen extends ConsumerStatefulWidget {
  const ApiCheckScreen({super.key});

  @override
  ConsumerState<ApiCheckScreen> createState() => _ApiCheckScreenState();
}

class _ApiCheckScreenState extends ConsumerState<ApiCheckScreen> {
  String _rest = '…';
  String _socket = '…';

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() {
      _rest = 'GET /api/v1/users/me …';
      _socket = 'connecting …';
    });

    try {
      final me = await ref.read(authApiProvider).me();
      _rest = 'OK\n${const JsonEncoder.withIndent('  ').convert(me.raw)}';
    } on ApiException catch (e) {
      _rest = 'FAILED ${e.statusCode ?? ''} ${e.kind.name}: ${e.message}';
    }
    if (mounted) setState(() {});

    try {
      final socket = await ref.read(socketServiceProvider).connect();
      _socket = 'connected, id=${socket.id}';
    } catch (e) {
      _socket = 'FAILED: $e';
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final mono = Theme.of(context).textTheme.bodySmall?.copyWith(fontFamily: 'monospace');
    return Scaffold(
      appBar: AppBar(
        title: const Text('API check'),
        actions: [
          IconButton(
            tooltip: 'Run again',
            onPressed: _run,
            icon: const Icon(PhosphorIconsRegular.arrowClockwise),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('API_BASE_URL: ${Env.apiBaseUrl}', style: mono),
          const Divider(height: 32),
          Text('REST', style: Theme.of(context).textTheme.titleSmall),
          SelectableText(_rest, style: mono),
          const Divider(height: 32),
          Text('Socket.io', style: Theme.of(context).textTheme.titleSmall),
          SelectableText(_socket, style: mono),
        ],
      ),
    );
  }
}
