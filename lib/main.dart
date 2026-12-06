import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const android = MethodChannel('com.vensar7.secret_santa/phone');
const page = 'https://kira-burtu.github.io/secret-santa/';

void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Тайный Санта',
    theme: ThemeData(colorSchemeSeed: const Color(0xff12614c)),
    home: const Santa(),
  ),
);

class Friend {
  const Friend(this.name, this.phone);
  final String name;
  final String phone;

  Map<String, String> toJson() => {'name': name, 'phone': phone};
}

Friend recipientFor(List<Friend> friends, int giver) =>
    friends[(giver + 1) % friends.length];

String giftLink(Friend recipient) =>
    Uri.parse(page)
        .replace(fragment: 'to=${Uri.encodeQueryComponent(recipient.name)}')
        .toString();

class Santa extends StatefulWidget {
  const Santa({super.key});

  @override
  State<Santa> createState() => _SantaState();
}

class _SantaState extends State<Santa> {
  File? _file;
  List<Friend> _friends = [];
  bool _busy = true;
  bool _sending = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final path = await android.invokeMethod<String>('filesDir');
      final file = File('$path/friends.json');
      final friends = await file.exists()
          ? (jsonDecode(await file.readAsString()) as List)
                .map(
                  (item) =>
                      Friend(item['name'] as String, item['phone'] as String),
                )
                .toList()
          : <Friend>[];
      if (mounted) {
        setState(() {
          _file = file;
          _friends = friends;
          _loadError = null;
          _busy = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadError = 'Не удалось прочитать список участников.';
          _busy = false;
        });
      }
    }
  }

  void _message(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _save(List<Friend> friends) async {
    setState(() => _busy = true);
    try {
      final file = _file!;
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(
        const JsonEncoder.withIndent('  ').convert(friends),
        flush: true,
      );
      await temporary.rename(file.path);
      if (mounted) setState(() => _friends = friends);
    } catch (_) {
      _message('Не удалось сохранить список.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit({int? index, Friend? contact}) async {
    final initial = index == null ? contact : _friends[index];
    final friend = await showDialog<Friend>(
      context: context,
      builder: (context) => FriendDialog(initial: initial),
    );
    if (!mounted || friend == null) return;
    final updated = [..._friends];
    if (index == null) {
      updated.add(friend);
    } else {
      updated[index] = friend;
    }
    await _save(updated);
  }

  Future<void> _contact() async {
    setState(() => _busy = true);
    Map<String, String>? contact;
    try {
      contact = await android.invokeMapMethod<String, String>('pickContact');
    } on PlatformException {
      _message('Не удалось открыть контакты. Можно ввести данные вручную.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && contact != null) {
      await _edit(contact: Friend(contact['name']!, contact['phone']!));
    }
  }

  Future<void> _sms(int index) async {
    final link = giftLink(recipientFor(_friends, index));
    setState(() => _busy = true);
    try {
      await android.invokeMethod<void>('sms', {
        'phone': _friends[index].phone,
        'body': 'Тайный Санта! Узнай, кому даришь подарок: $link',
      });
    } on PlatformException {
      _message('Не удалось открыть приложение для SMS.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_sending ? 'Рассылка SMS' : 'Тайный Санта')),
    body: _loadError != null
        ? Center(child: Text(_loadError!))
        : _file == null
        ? const Center(child: CircularProgressIndicator())
        : Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _sending
                      ? 'Откройте SMS для каждого участника и нажмите «Отправить» в приложении сообщений.'
                      : 'Добавьте участников по порядку. Каждый дарит следующему, а последний — первому.',
                ),
              ),
              Expanded(
                child: _friends.isEmpty
                    ? const Center(
                        child: Text('Добавьте минимум двух участников.'),
                      )
                    : ListView.builder(
                        itemCount: _friends.length,
                        itemBuilder: (context, index) {
                          final friend = _friends[index];
                          return ListTile(
                            leading: CircleAvatar(child: Text('${index + 1}')),
                            title: Text(friend.name),
                            subtitle: Text(friend.phone),
                            onTap: _busy || _sending
                                ? null
                                : () => _edit(index: index),
                            trailing: _sending
                                ? TextButton(
                                    onPressed: _busy ? null : () => _sms(index),
                                    child: const Text('Открыть SMS'),
                                  )
                                : IconButton(
                                    tooltip: 'Убрать из списка',
                                    onPressed: _busy
                                        ? null
                                        : () => _save(
                                            [..._friends]..removeAt(index),
                                          ),
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                    ),
                                  ),
                          );
                        },
                      ),
              ),
              SafeArea(
                minimum: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!_sending)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _busy ? null : () => _edit(),
                            icon: const Icon(Icons.person_add_outlined),
                            label: const Text('Добавить'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _contact,
                            icon: const Icon(Icons.contacts_outlined),
                            label: const Text('Из контактов'),
                          ),
                        ],
                      ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: _busy || _friends.length < 2
                          ? null
                          : () => setState(() => _sending = !_sending),
                      child: Text(
                        _sending ? 'К списку участников' : 'Подготовить SMS',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
  );
}

class FriendDialog extends StatefulWidget {
  const FriendDialog({super.key, this.initial});
  final Friend? initial;

  @override
  State<FriendDialog> createState() => _FriendDialogState();
}

class _FriendDialogState extends State<FriendDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _phone = TextEditingController(text: widget.initial?.phone);

  String get _normalizedPhone =>
      _phone.text.replaceAll(RegExp(r'[\s().-]'), '');

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Участник'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Имя'),
            validator: (value) => value!.trim().isEmpty ? 'Введите имя' : null,
          ),
          TextFormField(
            controller: _phone,
            decoration: const InputDecoration(labelText: 'Номер телефона'),
            keyboardType: TextInputType.phone,
            validator: (_) =>
                RegExp(r'^\+?[0-9]{5,15}$').hasMatch(_normalizedPhone)
                ? null
                : 'Проверьте номер телефона',
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, Friend(_name.text.trim(), _normalizedPhone));
          }
        },
        child: const Text('Сохранить'),
      ),
    ],
  );
}
