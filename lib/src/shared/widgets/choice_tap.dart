// lib/src/shared/widgets/choice_tap.dart

import 'package:flutter/material.dart';

import '../../design/tokens/app_colors.dart';

/// Makes [child] a control for the keyboard and the screen reader, not only for
/// the finger: it takes the focus, shows it, and answers to Enter and Space.
///
/// With [selected], it is one option of a group and says whether it is chosen.
/// With [label] (and [value]), those are read instead of the text in [child].
class ChoiceTap extends StatefulWidget {
  const ChoiceTap({
    super.key,
    required this.onTap,
    required this.child,
    this.selected,
    this.label,
    this.value,
    this.borderRadius = const BorderRadius.all(Radius.circular(10)),
  });

  final VoidCallback onTap;
  final Widget child;
  final bool? selected;
  final String? label;
  final String? value;
  final BorderRadius borderRadius;

  @override
  State<ChoiceTap> createState() => _ChoiceTapState();
}

class _ChoiceTapState extends State<ChoiceTap> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      selected: widget.selected,
      inMutuallyExclusiveGroup: widget.selected == null ? null : true,
      label: widget.label,
      value: widget.value,
      child: InkWell(
        borderRadius: widget.borderRadius,
        onTap: widget.onTap,
        onFocusChange: (bool focused) => setState(() => _focused = focused),
        // Drawn over the child, which is opaque and would hide the ink.
        child: Container(
          foregroundDecoration: _focused
              ? BoxDecoration(
                  borderRadius: widget.borderRadius,
                  border: Border.all(color: AppColors.textPrimary, width: 3),
                )
              : null,
          child: ExcludeSemantics(
            excluding: widget.label != null,
            child: widget.child,
          ),
        ),
      ),
    ),
  );
}

/// The scrolling fields of a form, above its buttons. Tab goes through all of
/// them before leaving: without it, the buttons below take the focus between
/// one field and another that is still out of view.
class FormFieldsArea extends StatelessWidget {
  const FormFieldsArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Expanded(child: FocusTraversalGroup(child: child));
}
