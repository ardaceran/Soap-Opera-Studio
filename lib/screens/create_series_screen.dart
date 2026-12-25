import 'package:flutter/material.dart';
import '../repository.dart';
import '../theme.dart';
import 'generation_status_screen.dart';

class CreateSeriesScreen extends StatefulWidget {
  const CreateSeriesScreen({super.key, this.onCreated});

  /// Called after the series is saved to the database (to refresh the home list).
  final VoidCallback? onCreated;

  @override
  State<CreateSeriesScreen> createState() => _CreateSeriesScreenState();
}

class _CreateSeriesScreenState extends State<CreateSeriesScreen> {
  static const _genres = ['Drama', 'Romance', 'Thriller', 'Comedy'];
  static const _settings = [
    'Izmir villa',
    'Hospital',
    'Corporate holding',
    'Village mansion',
  ];
  static const _roles = ['Hero', 'Villain', 'Mysterious', 'Comic'];

  static const _own = 'Write your own';
  static const _maxGenre = 40, _maxSetting = 120, _maxPremise = 500, _maxRole = 120;

  final _title = TextEditingController();
  final _premise = TextEditingController();
  final _ownGenre = TextEditingController();
  final _ownSetting = TextEditingController();
  String _genre = 'Drama'; // a preset, or _own
  String _setting = 'Izmir villa';
  final List<TextEditingController> _names = [
    TextEditingController(),
    TextEditingController(),
  ];
  final List<String> _charRoles = ['Hero', 'Mysterious']; // a preset, or _own
  final List<TextEditingController> _ownRoles = [
    TextEditingController(),
    TextEditingController(),
  ];
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _premise.dispose();
    _ownGenre.dispose();
    _ownSetting.dispose();
    for (final c in [..._names, ..._ownRoles]) {
      c.dispose();
    }
    super.dispose();
  }

  void _addCharacter() {
    setState(() {
      _names.add(TextEditingController());
      _charRoles.add('Villain');
      _ownRoles.add(TextEditingController());
    });
  }

  void _removeCharacter(int i) {
    setState(() {
      _names[i].dispose();
      _names.removeAt(i);
      _charRoles.removeAt(i);
      _ownRoles[i].dispose();
      _ownRoles.removeAt(i);
    });
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _submit() async {
    final names = <String>[];
    final roles = <String>[];
    for (var i = 0; i < _names.length; i++) {
      final n = _names[i].text.trim();
      if (n.isNotEmpty) {
        names.add(n);
        roles.add(_charRoles[i] == _own ? _ownRoles[i].text.trim() : _charRoles[i]);
      }
    }
    final title = _title.text.trim();
    if (title.isEmpty || names.length < 2) {
      _snack('A series title and at least 2 character names are required.');
      return;
    }
    final genre = _genre == _own ? _ownGenre.text.trim() : _genre;
    final setting = _setting == _own ? _ownSetting.text.trim() : _setting;
    if (genre.isEmpty || setting.isEmpty) {
      _snack('Write your own genre and setting, or pick one of the options.');
      return;
    }
    if (roles.contains('')) {
      _snack('Describe ${names[roles.indexOf('')]}, or pick one of the roles.');
      return;
    }
    if (!Repo.signedIn) {
      _snack('You need to sign in to create a series.');
      return;
    }
    setState(() => _saving = true);
    try {
      final id = await Repo.createSeries(
        title: title,
        genre: genre,
        setting: setting,
        names: names,
        roles: roles,
        premise: _premise.text,
      );
      widget.onCreated?.call();
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => GenerationStatusScreen(seriesId: id, title: title),
        ),
      );
    } catch (e) {
      if (mounted) _snack(errText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Text(
          text,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
      );

  /// The text field that appears under the chips when "Write your own" is picked.
  Widget _ownField(
          TextEditingController c, String label, String hint, int max) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextField(
          controller: c,
          autofocus: true,
          maxLength: max,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('New series',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            decoration: const InputDecoration(
              labelText: 'Series title',
              hintText: 'e.g. Red Villa',
              border: OutlineInputBorder(),
            ),
          ),
          _label('Story idea (optional)'),
          TextField(
            controller: _premise,
            minLines: 3,
            maxLines: 6,
            maxLength: _maxPremise,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText:
                  'A few sentences the AI builds the season around, e.g. After her '
                  'father dies, Emily comes home and learns the vineyard was left '
                  'to a stranger. Her mother is hiding something.',
              hintMaxLines: 4,
              border: OutlineInputBorder(),
            ),
          ),
          _label('Genre'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in [..._genres, _own])
                ChoiceChip(
                  avatar: g == _own ? const Icon(Icons.edit, size: 16) : null,
                  label: Text(g),
                  selected: _genre == g,
                  onSelected: (_) => setState(() => _genre = g),
                ),
            ],
          ),
          if (_genre == _own)
            _ownField(_ownGenre, 'Your genre', 'e.g. Black-comedy family drama',
                _maxGenre),
          _label('Setting'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in [..._settings, _own])
                ChoiceChip(
                  avatar: s == _own ? const Icon(Icons.edit, size: 16) : null,
                  label: Text(s),
                  selected: _setting == s,
                  onSelected: (_) => setState(() => _setting = s),
                ),
            ],
          ),
          if (_setting == _own)
            _ownField(
                _ownSetting,
                'Your setting',
                'e.g. A sinking fish restaurant on the Bosphorus, 1980s Istanbul',
                _maxSetting),
          _label('Characters (2–4)'),
          for (var i = 0; i < _names.length; i++)
            Card(
              color: kCard,
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _names[i],
                        decoration: InputDecoration(
                          labelText: 'Character ${i + 1}',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    DropdownButton<String>(
                      value: _charRoles[i],
                      underline: const SizedBox.shrink(),
                      dropdownColor: kVelvetDeep,
                      borderRadius: BorderRadius.circular(16),
                      items: [
                        for (final r in [..._roles, _own])
                          DropdownMenuItem<String>(value: r, child: Text(r)),
                      ],
                      selectedItemBuilder: (_) => [
                        for (final r in [..._roles, 'My own'])
                          Align(alignment: Alignment.centerLeft, child: Text(r)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _charRoles[i] = v);
                      },
                    ),
                    if (_names.length > 2)
                      IconButton(
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: () => _removeCharacter(i),
                      ),
                  ],
                ),
                if (_charRoles[i] == _own)
                  _ownField(_ownRoles[i], 'What are they like?',
                      'e.g. Charming, but hiding something', _maxRole),
                ]),
              ),
            ),
          if (_names.length < 4)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _addCharacter,
                icon: const Icon(Icons.add),
                label: const Text('Add character'),
              ),
            ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: kCard,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              children: [
                Icon(Icons.lock_outline, color: kGold, size: 18),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Reference images are generated for the characters and you approve them. Real people\'s faces are not used.',
                    style: TextStyle(color: kSage, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _submit,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : const Text('Save series and start the season plan'),
            ),
          ),
        ],
      ),
    );
  }
}
