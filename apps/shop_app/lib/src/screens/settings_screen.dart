import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:starparis_design/starparis_design.dart';

import '../app_config.dart';
import '../providers.dart';
import '../sales/roles_service.dart';
import '../sales/settings_service.dart';
import '../sales/workflow_service.dart';
import '../tour/app_tour.dart';

/// Settings — the values printed on every document, and the rate charged on
/// every invoice.
///
/// Owner only, and saved to the server: a shop that changes its TRN must change
/// it once, not once per device. The screen says plainly what it affects.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _trn = TextEditingController();
  final TextEditingController _address = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _vat = TextEditingController();
  final TextEditingController _orderPrefix = TextEditingController();
  final TextEditingController _invoicePrefix = TextEditingController();
  final TextEditingController _quotePrefix = TextEditingController();

  bool _busy = false;
  String? _loadedFrom;

  /// Fills the form the first time the server answers, and again after a save.
  void _fill(ShopSettings settings) {
    final stamp =
        '${settings.company.trn}|${settings.vatBps}|${settings.company.name}';
    if (_loadedFrom == stamp) return;
    _loadedFrom = stamp;
    _name.text = settings.company.name;
    _trn.text = settings.company.trn;
    _address.text = settings.company.address;
    _phone.text = settings.company.phone;
    _email.text = settings.company.email ?? '';
    _vat.text = settings.vatPercent;
    _orderPrefix.text = settings.orderPrefix;
    _invoicePrefix.text = settings.invoicePrefix;
    _quotePrefix.text = settings.quotePrefix;
  }

  @override
  void dispose() {
    for (final controller in <TextEditingController>[
      _name,
      _trn,
      _address,
      _phone,
      _email,
      _vat,
      _orderPrefix,
      _invoicePrefix,
      _quotePrefix,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final vat = double.tryParse(_vat.text.trim());
    if (vat == null || vat < 0 || vat > 100) {
      _say('VAT must be a percentage between 0 and 100.');
      return;
    }
    final trn = _trn.text.trim();
    if (trn.isNotEmpty && !RegExp(r'^\d{15}$').hasMatch(trn)) {
      _say('A UAE TRN is 15 digits.');
      return;
    }

    setState(() => _busy = true);
    final bootstrap = ref.read(bootstrapProvider);
    final service = SettingsService(
      baseUrl: AppConfig.apiBaseUrl,
      tokenProvider: bootstrap.auth.accessToken,
    );
    try {
      await service.save(
        name: _name.text.trim(),
        trn: trn,
        address: _address.text.trim(),
        phone: _phone.text.trim(),
        email: _email.text.trim(),
        vatBps: (vat * 100).round(),
        orderPrefix: _orderPrefix.text.trim(),
        invoicePrefix: _invoicePrefix.text.trim(),
        quotePrefix: _quotePrefix.text.trim(),
      );
      ref.invalidate(shopSettingsProvider);
      _say('Saved. New documents will use these details.');
    } catch (error) {
      _say('$error');
    } finally {
      service.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(shopSettingsProvider);

    return settings.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(StarSpace.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'Settings need a connection',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: StarSpace.sm),
              Text(
                '$error',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: StarSpace.md),
              FilledButton(
                onPressed: () => ref.invalidate(shopSettingsProvider),
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      ),
      data: (value) {
        _fill(value);
        return ListView(
          padding: const EdgeInsets.all(StarSpace.lg),
          children: <Widget>[
            ScreenHeader(
              title: 'Settings',
              subtitle: 'What is printed on every document, and the VAT the shop charges.',
              actions: <Widget>[
                FilledButton.icon(
                  onPressed: _busy ? null : _save,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Save'),
                ),
              ],
            ),
            StarSectionHeader(
              title: 'On every document',
              subtitle: 'Invoices, quotes and job tickets take these values the next time they are made.',
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(StarSpace.lg),
                child: Column(
                  children: <Widget>[
                    _field(_name, 'Registered name'),
                    _field(_trn, 'TRN', hint: '15 digits'),
                    _field(_address, 'Address', maxLines: 2),
                    Row(
                      children: <Widget>[
                        Expanded(child: _field(_phone, 'Phone')),
                        const SizedBox(width: StarSpace.md),
                        Expanded(child: _field(_email, 'Email')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: StarSpace.xl),
            StarSectionHeader(
              title: 'VAT',
              subtitle: 'Charged on new invoices. Issued invoices keep the rate they were made with — that is what makes them reproducible.',
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(StarSpace.lg),
                child: _field(_vat, 'Rate', suffix: '%', hint: '5.00'),
              ),
            ),
            const SizedBox(height: StarSpace.xl),
            StarSectionHeader(
              title: 'Number prefixes',
              subtitle: 'What a number starts with. Existing numbers never change; this affects the next one issued.',
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(StarSpace.lg),
                child: Row(
                  children: <Widget>[
                    Expanded(child: _field(_orderPrefix, 'Jobs')),
                    const SizedBox(width: StarSpace.md),
                    Expanded(child: _field(_invoicePrefix, 'Invoices')),
                    const SizedBox(width: StarSpace.md),
                    Expanded(child: _field(_quotePrefix, 'Quotes')),
                  ],
                ),
              ),
            ),
            const SizedBox(height: StarSpace.xl),
            StarSectionHeader(
              title: 'Roles',
              subtitle: 'The roles your staff hold. Add a role and choose what it may do.',
            ),
            const _RolesSection(),
            const SizedBox(height: StarSpace.xl),
            StarSectionHeader(
              title: 'Production workflow',
              subtitle: 'The steps every job splits into, and the role that does each one. New orders use this; existing jobs keep their tasks.',
            ),
            const _WorkflowSection(),
            const SizedBox(height: StarSpace.xl),
            StarSectionHeader(
              title: 'Help',
              subtitle: 'Replay the guided tour that walks new staff through the app.',
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.help_outline),
                title: const Text('Replay the guided tour'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => ref.read(appTourProvider.notifier).start(),
              ),
            ),
            const SizedBox(height: StarSpace.xl),
            Text(
              'Saved to the shop, not to this device: every counter prints the '
              'same name, TRN and rate.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: StarSpace.xxl),
          ],
        );
      },
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? hint,
    String? suffix,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: StarSpace.sm),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          suffixText: suffix,
        ),
      ),
    );
  }
}

/// The owner's roles: built-in ones plus the roles they created, each with the
/// permissions it carries. System roles are read-only.
class _RolesSection extends ConsumerStatefulWidget {
  const _RolesSection();

  @override
  ConsumerState<_RolesSection> createState() => _RolesSectionState();
}

class _RolesSectionState extends ConsumerState<_RolesSection> {
  late Future<List<Role>> _roles = _load();

  Future<List<Role>> _load() {
    final bootstrap = ref.read(bootstrapProvider);
    final service = RolesService(
      baseUrl: AppConfig.apiBaseUrl,
      tokenProvider: bootstrap.auth.accessToken,
    );
    return service.list().whenComplete(service.dispose);
  }

  void _refresh() => setState(() => _roles = _load());

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  RolesService _service() => RolesService(
    baseUrl: AppConfig.apiBaseUrl,
    tokenProvider: ref.read(bootstrapProvider).auth.accessToken,
  );

  Future<void> _add() async {
    final draft = await showDialog<_RoleDraft>(
      context: context,
      builder: (_) => const _RoleDialog(),
    );
    if (draft == null || !mounted) return;
    final service = _service();
    try {
      await service.create(draft.name, draft.permissions);
      _refresh();
    } catch (error) {
      _say('$error');
    } finally {
      service.dispose();
    }
  }

  Future<void> _edit(Role role) async {
    final draft = await showDialog<_RoleDraft>(
      context: context,
      builder: (_) => _RoleDialog(role: role),
    );
    if (draft == null || !mounted) return;
    final service = _service();
    try {
      await service.update(
        role.roleKey,
        name: draft.name,
        permissions: draft.permissions,
      );
      _refresh();
    } catch (error) {
      _say('$error');
    } finally {
      service.dispose();
    }
  }

  Future<void> _delete(Role role) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove "${role.name}"?'),
        content: const Text('Staff who hold this role must be reassigned first.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final service = _service();
    try {
      await service.delete(role.roleKey);
      _refresh();
    } catch (error) {
      _say('$error');
    } finally {
      service.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<List<Role>>(
      future: _roles,
      builder: (context, snapshot) {
        final roles = snapshot.data ?? const <Role>[];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(StarSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '${roles.length} role${roles.length == 1 ? '' : 's'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: _add,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add role'),
                    ),
                  ],
                ),
                const SizedBox(height: StarSpace.sm),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const StarSkeletonList(rows: 4, rowHeight: 48)
                else if (snapshot.hasError)
                  Text(
                    '${snapshot.error}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  )
                else
                  for (final role in roles)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        role.isSystem ? Icons.lock_outline : Icons.badge_outlined,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      title: Text(role.name),
                      subtitle: Text(
                        role.isSystem
                            ? 'Built-in'
                            : '${role.permissions.length} permission${role.permissions.length == 1 ? '' : 's'}',
                      ),
                      trailing: role.isSystem
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.delete_outline, size: 20),
                              tooltip: 'Remove role',
                              onPressed: () => _delete(role),
                            ),
                      onTap: role.isSystem ? null : () => _edit(role),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RoleDraft {
  const _RoleDraft({required this.name, required this.permissions});

  final String name;
  final Map<String, String> permissions;
}

class _RoleDialog extends StatefulWidget {
  const _RoleDialog({this.role});

  final Role? role;

  @override
  State<_RoleDialog> createState() => _RoleDialogState();
}

class _RoleDialogState extends State<_RoleDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.role?.name ?? '',
  );
  late final Set<String> _selected = {...?widget.role?.permissions.keys};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Map<String, String> get _permissions {
    final map = <String, String>{};
    for (final option in rolePermissionOptions) {
      if (_selected.contains(option.key)) map[option.key] = option.scope;
    }
    return map;
  }

  void _save() {
    final name = _name.text.trim();
    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Give the role a name.')),
      );
      return;
    }
    Navigator.pop(context, _RoleDraft(name: name, permissions: _permissions));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editing = widget.role != null;
    return AlertDialog(
      title: Text(editing ? 'Edit role' : 'New role'),
      content: SizedBox(
        width: dialogWidth(context, max: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              TextField(
                controller: _name,
                autofocus: !editing,
                decoration: const InputDecoration(labelText: 'Role name'),
              ),
              const SizedBox(height: StarSpace.md),
              Text('Permissions', style: theme.textTheme.titleSmall),
              const SizedBox(height: StarSpace.xs),
              Text(
                'What this role is allowed to do.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: StarSpace.sm),
              for (final option in rolePermissionOptions)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                  title: Text(option.label),
                  value: _selected.contains(option.key),
                  onChanged: (checked) => setState(() {
                    if (checked ?? false) {
                      _selected.add(option.key);
                    } else {
                      _selected.remove(option.key);
                    }
                  }),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(editing ? 'Save' : 'Create'),
        ),
      ],
    );
  }
}

/// The production flow: the ordered stages every job splits into, and the role
/// that does each one. Editing it changes what new orders create — jobs already
/// on the board keep their tasks.
class _WorkflowSection extends ConsumerStatefulWidget {
  const _WorkflowSection();

  @override
  ConsumerState<_WorkflowSection> createState() => _WorkflowSectionState();
}

class _WorkflowSectionState extends ConsumerState<_WorkflowSection> {
  bool _loaded = false;
  bool _busy = false;
  List<Role> _roles = const <Role>[];
  final List<_StageDraft> _stages = <_StageDraft>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final stage in _stages) {
      stage.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final bootstrap = ref.read(bootstrapProvider);
    final rolesService = RolesService(
      baseUrl: AppConfig.apiBaseUrl,
      tokenProvider: bootstrap.auth.accessToken,
    );
    final workflowService = WorkflowService(
      baseUrl: AppConfig.apiBaseUrl,
      tokenProvider: bootstrap.auth.accessToken,
    );
    try {
      final roles = await rolesService.list();
      final stages = await workflowService.list();
      if (!mounted) return;
      setState(() {
        _roles = roles;
        _stages
          ..clear()
          ..addAll(stages.map((s) => _StageDraft(s.name, s.role)));
        _loaded = true;
      });
    } finally {
      rolesService.dispose();
      workflowService.dispose();
    }
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _add() {
    setState(() {
      _stages.add(
        _StageDraft('', _roles.isEmpty ? 'operator' : _roles.first.roleKey),
      );
    });
  }

  void _remove(int index) {
    setState(() => _stages.removeAt(index).dispose());
  }

  void _move(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _stages.length) return;
    setState(() {
      final stage = _stages.removeAt(index);
      _stages.insert(target, stage);
    });
  }

  Future<void> _save() async {
    for (final stage in _stages) {
      if (stage.name.text.trim().length < 2) {
        _say('Give every stage a name.');
        return;
      }
    }
    setState(() => _busy = true);
    final service = WorkflowService(
      baseUrl: AppConfig.apiBaseUrl,
      tokenProvider: ref.read(bootstrapProvider).auth.accessToken,
    );
    try {
      await service.save([
        for (final s in _stages) (name: s.name.text.trim(), role: s.role),
      ]);
      _say('Workflow saved. New orders use it; existing jobs keep their tasks.');
    } catch (error) {
      _say('$error');
    } finally {
      service.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(StarSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    _loaded
                        ? '${_stages.length} stage${_stages.length == 1 ? '' : 's'}'
                        : '',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _busy ? null : _save,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Save'),
                ),
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : _add,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add stage'),
                ),
              ],
            ),
            const SizedBox(height: StarSpace.sm),
            if (!_loaded)
              const StarSkeletonList(rows: 4, rowHeight: 56)
            else if (_stages.isEmpty)
              Text(
                'No stages yet.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              for (var i = 0; i < _stages.length; i++) _stageRow(theme, i),
          ],
        ),
      ),
    );
  }

  Widget _stageRow(ThemeData theme, int index) {
    final stage = _stages[index];
    return Padding(
      padding: const EdgeInsets.only(bottom: StarSpace.sm),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.drag_indicator,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: StarSpace.sm),
          Expanded(
            child: TextField(
              controller: stage.name,
              decoration: InputDecoration(
                labelText: 'Stage ${index + 1}',
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: StarSpace.sm),
          SizedBox(
            width: 180,
            child: DropdownButton<String>(
              value: _roles.any((r) => r.roleKey == stage.role)
                  ? stage.role
                  : null,
              isExpanded: true,
              items: _roles
                  .map(
                    (role) => DropdownMenuItem<String>(
                      value: role.roleKey,
                      child: Text(role.name, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(growable: false),
              onChanged: (value) =>
                  setState(() => stage.role = value ?? stage.role),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.arrow_upward, size: 18),
            tooltip: 'Move up',
            onPressed: index == 0 ? null : () => _move(index, -1),
          ),
          IconButton(
            icon: const Icon(Icons.arrow_downward, size: 18),
            tooltip: 'Move down',
            onPressed: index == _stages.length - 1 ? null : () => _move(index, 1),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 18),
            tooltip: 'Remove stage',
            onPressed: () => _remove(index),
          ),
        ],
      ),
    );
  }
}

class _StageDraft {
  _StageDraft(String name, this.role) : name = TextEditingController(text: name);

  final TextEditingController name;
  String role;

  void dispose() => name.dispose();
}
