import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/cloud/cloud_api_features.dart';
import '../../data/cloud/cloud_client.dart';
import '../../data/cloud/cloud_models.dart';
import '../../shared/ui/ui.dart';
import '../cloud/cloud_account.dart';

/// The web's `MetaInput` (`components/asset/panels.tsx`) for one metadata field: a check box,
/// a list, several lines, a date or time, a number or a line of text, with the field's name
/// above it.
class BulkMetaInput extends ConsumerStatefulWidget {
  const BulkMetaInput({super.key, required this.field, required this.value, required this.onChanged});

  final MetadataField field;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  ConsumerState<BulkMetaInput> createState() => _BulkMetaInputState();
}

class _BulkMetaInputState extends ConsumerState<BulkMetaInput> {
  late final _text = TextEditingController(text: widget.value);
  late List<String> _options = widget.field.options;

  @override
  void initState() {
    super.initState();
    if (widget.field.isList && _options.isEmpty) unawaited(_loadOptions());
  }

  Future<void> _loadOptions() async {
    try {
      final options = await ref.read(cloudApiProvider).metadataOptions(widget.field.metadataId);
      if (mounted) setState(() => _options = options);
    } on CloudException {
      // Only the value already chosen is offered.
    }
  }

  @override
  void didUpdateWidget(BulkMetaInput old) {
    super.didUpdateWidget(old);
    if (old.field.relationId != widget.field.relationId) {
      _options = widget.field.options;
      if (widget.field.isList && _options.isEmpty) unawaited(_loadOptions());
    }
    if (widget.value != _text.text) _text.text = widget.value;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final f = widget.field;
    final current = DateTime.tryParse(widget.value) ?? DateTime.now();
    var d = current;
    var t = TimeOfDay.fromDateTime(current);
    if (f.type != MetaType.time) {
      final date = await showDatePicker(
        context: context,
        initialDate: current,
        firstDate: DateTime(1900),
        lastDate: DateTime(2200),
      );
      if (date == null || !mounted) return;
      d = date;
    }
    if (f.type != MetaType.date) {
      final time = await showTimePicker(context: context, initialTime: t);
      if (time == null || !mounted) return;
      t = time;
    }
    String two(int n) => '$n'.padLeft(2, '0');
    widget.onChanged(switch (f.type) {
      MetaType.date => '${d.year}-${two(d.month)}-${two(d.day)}',
      MetaType.time => '${two(t.hour)}:${two(t.minute)}:00',
      _ => '${d.year}-${two(d.month)}-${two(d.day)}T${two(t.hour)}:${two(t.minute)}:00',
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mam;
    final f = widget.field;
    final label = Text(
      f.name,
      style: TextStyle(fontSize: MamType.xs, color: c.fgFaint),
    );
    Widget labelled(Widget control) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [label, const SizedBox(height: 2), control],
    );
    switch (f.type) {
      case MetaType.staticText || -1:
        return labelled(Text(widget.value.isEmpty ? '—' : widget.value, style: TextStyle(fontSize: MamType.sm)));
      case MetaType.check:
        return Row(
          children: [
            Expanded(child: label),
            MamCheckbox(
              value: widget.value == 'true' || widget.value == '1',
              onChanged: (v) => widget.onChanged('$v'),
            ),
          ],
        );
      case MetaType.list || MetaType.relationalList:
        const none = '\u0000none';
        return labelled(
          MamFormSelect<String>(
            value: widget.value.isEmpty ? none : widget.value,
            semanticLabel: f.name,
            options: [
              const MamOption(none, '—'),
              for (final o in {widget.value, ..._options})
                if (o.isNotEmpty) MamOption(o, o),
            ],
            onChanged: (v) => widget.onChanged(v == none ? '' : v),
          ),
        );
      case MetaType.multiline:
        return labelled(
          MamInput(
            controller: _text,
            semanticLabel: f.name,
            minLines: 3,
            maxLines: 3,
            keyboardType: TextInputType.multiline,
            onChanged: widget.onChanged,
          ),
        );
      case MetaType.date || MetaType.time || MetaType.dateTime:
        return labelled(
          Row(
            children: [
              Expanded(
                child: MamInput(
                  controller: _text,
                  semanticLabel: f.name,
                  placeholder: switch (f.type) {
                    MetaType.date => 'YYYY-MM-DD',
                    MetaType.time => 'HH:MM:SS',
                    _ => 'YYYY-MM-DDTHH:MM:SS',
                  },
                  onChanged: widget.onChanged,
                ),
              ),
              const SizedBox(width: 4),
              MamButton.icon(
                icon: LucideIcons.calendar,
                tooltip: f.name,
                variant: MamButtonVariant.standard,
                size: MamButtonSize.sm,
                onPressed: () => unawaited(_pick()),
              ),
            ],
          ),
        );
      default:
        final number = f.type == MetaType.integer || f.type == MetaType.decimal;
        return labelled(
          MamInput(
            controller: _text,
            semanticLabel: f.name,
            keyboardType: number ? TextInputType.numberWithOptions(decimal: f.type == MetaType.decimal) : null,
            onChanged: widget.onChanged,
          ),
        );
    }
  }
}

