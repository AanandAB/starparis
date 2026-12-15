import 'dart:convert';

import 'package:http/http.dart' as http;

/// One production stage: a name and the role that does it.
class WorkflowStage {
  const WorkflowStage({
    required this.stageKey,
    required this.name,
    required this.role,
  });

  factory WorkflowStage.fromJson(Map<String, Object?> json) => WorkflowStage(
    stageKey: json['stage_key'] as String? ?? '',
    name: json['name'] as String? ?? '',
    role: json['required_role'] as String? ?? '',
  );

  final String stageKey;
  final String name;
  final String role;
}

/// The workflow is shop-wide reference data, so editing it is network-only —
/// same rule as staff and roles.
class WorkflowService {
  WorkflowService({
    required this.baseUrl,
    required this.tokenProvider,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final Future<String?> Function() tokenProvider;
  final http.Client _client;

  Future<List<WorkflowStage>> list() async {
    final body = await _send('GET', '/v1/workflow/stages');
    return _parse(body);
  }

  /// Replaces the whole ordered list in one call.
  Future<List<WorkflowStage>> save(
    List<({String name, String role})> stages,
  ) async {
    final body = await _send('PUT', '/v1/workflow/stages', <String, Object?>{
      'stages': stages
          .map((s) => <String, Object?>{'name': s.name, 'role': s.role})
          .toList(),
    });
    return _parse(body);
  }

  List<WorkflowStage> _parse(Map<String, Object?> body) {
    final rows = (body['stages'] as List<Object?>? ?? const <Object?>[])
        .cast<Map<String, Object?>>();
    return rows.map(WorkflowStage.fromJson).toList(growable: false);
  }

  Future<Map<String, Object?>> _send(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final token = await tokenProvider();
    if (token == null) throw StateError('Sign in again to edit the workflow.');

    final request = http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers['content-type'] = 'application/json'
      ..headers['authorization'] = 'Bearer $token';
    if (body != null) request.body = jsonEncode(body);

    final response = await http.Response.fromStream(
      await _client.send(request).timeout(const Duration(seconds: 20)),
    );

    if (response.statusCode == 403) {
      throw StateError('Only the owner can edit the workflow.');
    }
    if (response.statusCode >= 400) {
      final decoded = jsonDecode(response.body) as Map;
      final error = (decoded['error'] as Map?)?.cast<String, Object?>();
      throw StateError(
        error?['message'] as String? ??
            'Workflow request failed (${response.statusCode}).',
      );
    }
    return (jsonDecode(response.body) as Map).cast<String, Object?>();
  }

  void dispose() => _client.close();
}
