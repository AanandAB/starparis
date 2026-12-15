import 'dart:convert';

import 'package:http/http.dart' as http;

/// One role in the shop — system or custom — with its permission set.
class Role {
  const Role({
    required this.roleKey,
    required this.name,
    required this.isSystem,
    required this.permissions,
  });

  factory Role.fromJson(Map<String, Object?> json) => Role(
    roleKey: json['role_key'] as String? ?? '',
    name: json['name'] as String? ?? '',
    isSystem: json['is_system'] == true,
    permissions:
        (json['permissions'] as Map?)?.cast<String, String>() ??
        const <String, String>{},
  );

  final String roleKey;
  final String name;
  final bool isSystem;

  /// Permission key → scope (e.g. `{'task.update': 'own'}`).
  final Map<String, String> permissions;
}

/// A permission the owner can give a role, with its label and default scope.
class RolePermissionOption {
  const RolePermissionOption(this.key, this.label, this.scope);

  final String key;
  final String label;

  /// The scope the permission is granted at when ticked.
  final String scope;
}

/// The permissions a role can carry, in display order. The shop's keys —
/// `user.manage`, `settings.manage`, `audit.view`, `export.data` — are left out
/// on purpose: a custom role should never be handed the shop.
const List<RolePermissionOption> rolePermissionOptions = <RolePermissionOption>[
  RolePermissionOption('order.view', 'See orders', 'own'),
  RolePermissionOption('order.create', 'Create orders', 'all'),
  RolePermissionOption('quote.create', 'Create quotes', 'all'),
  RolePermissionOption('price.edit', 'Edit prices & catalogue', 'all'),
  RolePermissionOption('cost.view', 'See cost prices', 'all'),
  RolePermissionOption('discount.apply', 'Apply discounts', 'own'),
  RolePermissionOption('invoice.issue', 'Issue invoices', 'all'),
  RolePermissionOption('payment.take', 'Take payments', 'all'),
  RolePermissionOption('task.assign', 'Assign tasks to others', 'all'),
  RolePermissionOption('task.update', 'Claim & do tasks', 'own'),
  RolePermissionOption('vendor.manage', 'Manage vendors', 'all'),
  RolePermissionOption('report.view', 'View reports', 'all'),
];

/// Roles are the owner's to define, so this is network-only — same rule as
/// staff: rights are a shop-wide fact, and an offline tablet must not invent a
/// role.
class RolesService {
  RolesService({
    required this.baseUrl,
    required this.tokenProvider,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final Future<String?> Function() tokenProvider;
  final http.Client _client;

  Future<List<Role>> list() async {
    final body = await _send('GET', '/v1/roles');
    final rows = (body['roles'] as List<Object?>? ?? const <Object?>[])
        .cast<Map<String, Object?>>();
    return rows.map(Role.fromJson).toList(growable: false);
  }

  Future<Role> create(String name, Map<String, String> permissions) async {
    final body = await _send('POST', '/v1/roles', <String, Object?>{
      'name': name,
      'permissions': permissions,
    });
    return Role.fromJson((body['role']! as Map).cast<String, Object?>());
  }

  Future<Role> update(
    String roleKey, {
    String? name,
    Map<String, String>? permissions,
  }) async {
    final body = await _send('PATCH', '/v1/roles/$roleKey', <String, Object?>{
      'name': ?name,
      'permissions': ?permissions,
    });
    return Role.fromJson((body['role']! as Map).cast<String, Object?>());
  }

  Future<void> delete(String roleKey) async {
    await _send('DELETE', '/v1/roles/$roleKey');
  }

  Future<Map<String, Object?>> _send(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final token = await tokenProvider();
    if (token == null) throw StateError('Sign in again to manage roles.');

    final request = http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers['content-type'] = 'application/json'
      ..headers['authorization'] = 'Bearer $token';
    if (body != null) request.body = jsonEncode(body);

    final response = await http.Response.fromStream(
      await _client.send(request).timeout(const Duration(seconds: 20)),
    );

    if (response.statusCode == 403) {
      throw StateError('Only the owner can manage roles.');
    }
    if (response.statusCode >= 400) {
      final decoded = jsonDecode(response.body) as Map;
      final error = (decoded['error'] as Map?)?.cast<String, Object?>();
      throw StateError(
        error?['message'] as String? ??
            'Role request failed (${response.statusCode}).',
      );
    }
    return (jsonDecode(response.body) as Map).cast<String, Object?>();
  }

  void dispose() => _client.close();
}
