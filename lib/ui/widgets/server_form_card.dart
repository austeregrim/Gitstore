import 'package:material_ui/material_ui.dart';

import '../../models/server_config.dart';
import '../../services/store_controller.dart';

class ServerFormCard extends StatefulWidget {
  final StoreController controller;
  final ServerConfig? existing;
  final VoidCallback? onSaved;
  final VoidCallback? onCancel;

  const ServerFormCard({
    super.key,
    required this.controller,
    this.existing,
    this.onSaved,
    this.onCancel,
  });

  @override
  State<ServerFormCard> createState() => _ServerFormCardState();
}

class _ServerFormCardState extends State<ServerFormCard> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelCtrl;
  late final TextEditingController _urlCtrl;
  late final TextEditingController _tokenCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _topicCtrl;
  late bool _allowSelfSigned;
  bool _clearToken = false;
  bool _obscureToken = true;
  bool _testing = false;
  bool _saving = false;
  String? _statusMessage;
  bool _statusOk = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _labelCtrl = TextEditingController(text: e?.label ?? '');
    _urlCtrl = TextEditingController(text: e?.baseUrl ?? '');
    _tokenCtrl = TextEditingController();
    _ownerCtrl = TextEditingController(text: e?.ownerFilter ?? '');
    _topicCtrl = TextEditingController(text: e?.topicFilter ?? '');
    _allowSelfSigned = e?.allowSelfSignedTls ?? false;
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _urlCtrl.dispose();
    _tokenCtrl.dispose();
    _ownerCtrl.dispose();
    _topicCtrl.dispose();
    super.dispose();
  }

  ServerConfig _draft() {
    final id = widget.existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
    final url = _urlCtrl.text.trim();
    final label = _labelCtrl.text.trim().isNotEmpty
        ? _labelCtrl.text.trim()
        : (Uri.tryParse(url)?.host ?? 'Gitea');
    return ServerConfig(
      id: id,
      label: label,
      baseUrl: url,
      allowSelfSignedTls: _allowSelfSigned,
      ownerFilter: _ownerCtrl.text.trim(),
      topicFilter: _topicCtrl.text.trim(),
      hasToken: widget.existing?.hasToken ?? false,
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );
  }

  Future<void> _test() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _testing = true;
      _statusMessage = null;
    });
    final res = await widget.controller.testServer(
      _draft(),
      token: _tokenCtrl.text.trim().isNotEmpty ? _tokenCtrl.text.trim() : null,
    );
    if (!mounted) return;
    setState(() {
      _testing = false;
      _statusOk = res.ok;
      _statusMessage = res.ok
          ? 'Connected to Gitea ${res.version ?? ''}${res.username != null ? ' as ${res.username}' : ''}'
          : (res.error ?? 'Connection failed');
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    await widget.controller.saveServer(
      _draft(),
      token: _tokenCtrl.text.trim().isNotEmpty ? _tokenCtrl.text.trim() : null,
      clearToken: _clearToken,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    widget.onSaved?.call();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final urlText = _urlCtrl.text.trim().toLowerCase();
    final isHttp = urlText.startsWith('http://');

    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _urlCtrl,
            decoration: const InputDecoration(
              labelText: 'Gitea Server URL',
              hintText: 'https://git.example.com',
              prefixIcon: Icon(Icons.dns_rounded),
            ),
            keyboardType: TextInputType.url,
            onChanged: (_) => setState(() {}),
            validator: (v) {
              final s = (v ?? '').trim();
              if (s.isEmpty) return 'Enter a server URL';
              final uri = Uri.tryParse(s);
              if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
                return 'Enter a valid http:// or https:// URL';
              }
              return null;
            },
          ),
          if (isHttp) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, size: 16, color: scheme.tertiary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Cleartext HTTP connection — recommended only on trusted LAN/VPN networks.',
                    style: TextStyle(fontSize: 12, color: scheme.tertiary),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          TextFormField(
            controller: _labelCtrl,
            decoration: const InputDecoration(
              labelText: 'Label (optional)',
              hintText: 'Homelab Gitea',
              prefixIcon: Icon(Icons.label_outline_rounded),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _tokenCtrl,
            obscureText: _obscureToken,
            decoration: InputDecoration(
              labelText: widget.existing?.hasToken == true
                  ? 'API Token (leave blank to keep saved)'
                  : 'API Token (optional, for private repos)',
              prefixIcon: const Icon(Icons.key_rounded),
              suffixIcon: IconButton(
                icon: Icon(_obscureToken ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => _obscureToken = !_obscureToken),
              ),
            ),
          ),
          if (widget.existing?.hasToken == true)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Remove saved API token'),
              value: _clearToken,
              onChanged: (v) => setState(() => _clearToken = v ?? false),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _ownerCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Owner/Org filter',
                    hintText: 'Optional',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _topicCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Topic filter',
                    hintText: 'Optional',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Allow self-signed TLS certificate'),
            subtitle: const Text('Enable only for trusted private servers'),
            value: _allowSelfSigned,
            onChanged: (v) => setState(() => _allowSelfSigned = v),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _statusOk ? scheme.secondaryContainer : scheme.errorContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _statusMessage!,
                style: TextStyle(
                  color: _statusOk ? scheme.onSecondaryContainer : scheme.onErrorContainer,
                  fontSize: 13,
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _testing || _saving ? null : _test,
                icon: _testing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.network_check_rounded),
                label: const Text('Test'),
              ),
              const Spacer(),
              if (widget.onCancel != null) ...[
                TextButton(
                  onPressed: _saving ? null : widget.onCancel,
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
              ],
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(widget.existing == null ? 'Add Server' : 'Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
