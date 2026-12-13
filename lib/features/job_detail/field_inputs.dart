import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A text field that saves to the local database as you type (debounced)
/// and picks up changes that arrive from sync when you're not editing it.
class SavingTextField extends StatefulWidget {
  const SavingTextField({
    super.key,
    required this.value,
    required this.onSave,
    this.hint,
    this.number = false,
    this.maxLines = 1,
  });

  final String value;
  final ValueChanged<String> onSave;
  final String? hint;
  final bool number;
  final int maxLines;

  @override
  State<SavingTextField> createState() => _SavingTextFieldState();
}

class _SavingTextFieldState extends State<SavingTextField> {
  late final _controller = TextEditingController(text: widget.value);
  final _focus = FocusNode();
  Timer? _debounce;

  @override
  void didUpdateWidget(SavingTextField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    if (_debounce?.isActive ?? false) {
      _debounce!.cancel();
      widget.onSave(_controller.text);
    }
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed(String v) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 400),
      () => widget.onSave(v),
    );
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    focusNode: _focus,
    onChanged: _changed,
    maxLines: widget.maxLines,
    minLines: 1,
    keyboardType: widget.number
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    inputFormatters: widget.number
        ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))]
        : null,
    decoration: InputDecoration(hintText: widget.hint),
  );
}

class YesNoField extends StatelessWidget {
  const YesNoField({super.key, required this.value, required this.onChanged});
  final bool? value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<bool>(
    emptySelectionAllowed: true,
    showSelectedIcon: false,
    segments: const [
      ButtonSegment(
        value: true,
        label: Text('Yes'),
        icon: Icon(Icons.check_rounded),
      ),
      ButtonSegment(
        value: false,
        label: Text('No'),
        icon: Icon(Icons.close_rounded),
      ),
    ],
    selected: {?value},
    onSelectionChanged: (s) {
      if (s.isNotEmpty) onChanged(s.first);
    },
  );
}
