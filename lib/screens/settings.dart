import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../logic.dart';
import '../board.dart';
import '../chess.dart';
import '../store.dart';
import '../ui.dart';

const _channel = MethodChannel('gmsigma/engine');

/// Настройки: ежедневное напоминание и резервная копия.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int? reminder; // минуты от полуночи, null — выключено
  bool loaded = false;
  bool allowed = true; // уведомления разрешены в Android

  @override
  void initState() {
    super.initState();
    _channel.invokeMethod<int>('getReminder').then((v) {
      if (mounted) {
        setState(() {
          reminder = v;
          loaded = true;
        });
      }
    }).catchError((Object _) {
      if (mounted) setState(() => loaded = true);
    });
    _checkAllowed();
  }

  Future<void> _checkAllowed() async {
    try {
      final ok = await _channel.invokeMethod<bool>('notificationsAllowed');
      if (mounted) setState(() => allowed = ok ?? true);
    } catch (_) {
      // Канал недоступен (тесты) — предупреждение не показываем.
    }
  }

  Future<void> _setReminder(int? minutes) async {
    try {
      await _channel.invokeMethod('setReminder', {'minutes': minutes});
      setState(() => reminder = minutes);
      // Запрос разрешения асинхронный: проверяем чуть позже, после ответа пользователя.
      Future<void>.delayed(const Duration(seconds: 3), _checkAllowed);
    } catch (e) {
      if (mounted) toast(context, 'Не удалось: $e');
    }
  }

  Future<void> _pickTime() async {
    final cur = reminder ?? 19 * 60;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: cur ~/ 60, minute: cur % 60));
    if (t != null) await _setReminder(t.hour * 60 + t.minute);
  }

  Future<void> _export() async {
    final s = Store.instance;
    try {
      final r = await _channel.invokeMethod<String>('exportBackup', {
        'content': s.exportBackup(),
        'name': 'gmsigma-backup-${dayKey(DateTime.now())}.json',
      });
      if (mounted && r != null) toast(context, 'Резервная копия сохранена');
    } catch (e) {
      if (mounted) toast(context, 'Не удалось сохранить: $e');
    }
  }

  Future<void> _import() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Восстановить из копии?'),
        content: const Text('Текущий прогресс, партии и повторения будут заменены данными из файла. Это нельзя отменить — '
            'при необходимости сначала сохраните текущую копию.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Отмена')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Выбрать файл')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final text = await _channel.invokeMethod<String>('importBackup');
      if (text == null) return; // отменил выбор файла
      await Store.instance.restoreBackup(text);
      if (mounted) toast(context, 'Данные восстановлены');
    } on FormatException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (e) {
      if (mounted) toast(context, 'Не удалось восстановить: $e');
    }
  }

  String _fmt(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: PageList(children: [
        const SectionLabel('ЦВЕТ ДОСКИ'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (index, style) in boardStyles.indexed)
              ChoiceChip(
                showCheckmark: false,
                avatar: Row(children: [
                  for (final color in [style.$2, style.$3]) Expanded(child: ColoredBox(color: color, child: const SizedBox.expand())),
                ]),
                label: Text(style.$1),
                selected: Store.instance.boardStyle == index,
                onSelected: (_) {
                  setState(() => Store.instance.boardStyle = index);
                  Store.instance.save();
                },
              ),
          ]),
        ),
        const SectionLabel('ОФОРМЛЕНИЕ'),
        SwitchListTile(
          value: Store.instance.lightTheme,
          onChanged: (v) {
            Store.instance.lightTheme = v;
            Store.instance.save();
          },
          title: const Text('Светлая тема'),
          subtitle: const Text('После переключения приложение откроется с главной'),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 8, children: [
            for (final (i, label) in const [(0, 'Фигуры: рисунки'), (1, 'Фигуры: символы')])
              ChoiceChip(
                showCheckmark: false,
                avatar: SizedBox.square(dimension: 22, child: PieceView(Piece(color: Side.white, role: Role.knight), set: i)),
                label: Text(label),
                selected: Store.instance.pieceSet == i,
                onSelected: (_) {
                  setState(() => Store.instance.pieceSet = i);
                  Store.instance.save();
                },
              ),
          ]),
        ),
        SwitchListTile(
          value: Store.instance.animations,
          onChanged: (v) {
            setState(() => Store.instance.animations = v);
            Store.instance.save();
          },
          title: const Text('Анимация'),
          subtitle: const Text('Движение фигур и переходы между экранами'),
        ),
        SwitchListTile(
          value: Store.instance.moveSound,
          onChanged: (v) {
            setState(() => Store.instance.moveSound = v);
            Store.instance.save();
          },
          title: const Text('Звук хода'),
          subtitle: const Text('Системный щелчок; зависит от звуков касания в Android'),
        ),
        SwitchListTile(
          value: Store.instance.haptics,
          onChanged: (v) {
            setState(() => Store.instance.haptics = v);
            Store.instance.save();
          },
          title: const Text('Вибрация при ходе'),
        ),
        const SectionLabel('НАПОМИНАНИЕ'),
        SwitchListTile(
          value: reminder != null,
          onChanged: loaded ? (v) => _setReminder(v ? 19 * 60 : null) : null,
          title: const Text('Напоминать каждый день'),
          subtitle: const Text('Задача дня и повторения. Если план дня выполнен — не беспокоит.'),
        ),
        if (reminder != null) ...[
          if (!allowed)
            InfoBox('Уведомления для GMSigma запрещены в настройках Android — напоминание не появится.', color: Palette.warn),
          ListTile(
            title: const Text('Время'),
            trailing: Text(_fmt(reminder!), style: TextStyle(fontSize: 18, color: Palette.textStrong)),
            onTap: _pickTime,
          ),
          ListTile(
            title: const Text('Проверить уведомление'),
            subtitle: const Text('Показать прямо сейчас'),
            onTap: () => _channel.invokeMethod('testReminder'),
          ),
        ],
        const SectionLabel('РЕЗЕРВНАЯ КОПИЯ'),
        ListTile(
          leading: const Icon(Icons.save_alt),
          title: const Text('Сохранить копию в файл'),
          subtitle: const Text('Прогресс, повторения, партии — один файл .json'),
          onTap: _export,
        ),
        ListTile(
          leading: const Icon(Icons.restore),
          title: const Text('Восстановить из файла'),
          subtitle: const Text('Например, на новом телефоне'),
          onTap: _import,
        ),
      ]),
    );
  }
}
