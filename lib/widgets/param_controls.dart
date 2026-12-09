// Reusable musician-friendly parameter controls for all 7 DTX700 menus.
// `ParamSliderRow` delegates precision input, double-click reset, scroll wheel,
// and Shift/Ctrl fine-tune to `StudioFader`.

import 'package:flutter/material.dart';

import 'rotary_controls.dart';

class ParamSliderRow extends StatelessWidget {
  const ParamSliderRow({
    super.key,
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.defaultValue,
    this.divisions,
    this.decimals = 0,
    this.fineStep,
    this.icon,
    this.minHint,
    this.maxHint,
  });

  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final double? defaultValue;
  final int? divisions;
  final int decimals;
  final double? fineStep;
  final IconData? icon;
  final String? minHint;
  final String? maxHint;
  final ValueChanged<double> onChanged;

  double get _inferredDefault {
    if (defaultValue != null) return defaultValue!;
    if (min < 0 && max > 0) return 0.0;
    if (max == 127 && min == 0) return 100.0;
    return min;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          StudioFader(
            label: label,
            value: value,
            min: min,
            max: max,
            defaultValue: _inferredDefault,
            valueText: valueText,
            decimals: decimals,
            fineStep: fineStep,
            icon: icon,
            onChanged: onChanged,
          ),
          if (minHint != null || maxHint != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    minHint ?? '',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    maxHint ?? '',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class ParamDropdownRow<T> extends StatelessWidget {
  const ParamDropdownRow({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.itemLabel,
    this.width = 210,
  });

  final String label;
  final T value;
  final List<T> items;
  final ValueChanged<T> onChanged;
  final String Function(T)? itemLabel;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: DropdownButtonFormField<T>(
        value: items.contains(value) ? value : items.first,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        items: <DropdownMenuItem<T>>[
          for (final item in items)
            DropdownMenuItem<T>(
              value: item,
              child: Text(
                itemLabel != null ? itemLabel!(item) : '$item',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }
}

class ParamSwitchTile extends StatelessWidget {
  const ParamSwitchTile({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(
        label,
        style: Theme.of(context)
            .textTheme
            .bodyMedium
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: subtitle != null ? Text(subtitle!) : null,
      value: value,
      onChanged: onChanged,
    );
  }
}

/// Compact multi-column responsive grid (2–3 columns on desktop/tablet, 1 on narrow).
class CompactParamGrid extends StatelessWidget {
  const CompactParamGrid({
    super.key,
    required this.children,
    this.minColumnWidth = 240,
    this.spacing = 12,
  });

  final List<Widget> children;
  final double minColumnWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = (constraints.maxWidth / minColumnWidth).floor().clamp(1, 3);
        final itemWidth =
            (constraints.maxWidth - spacing * (cols - 1)) / cols;
        return Wrap(
          spacing: spacing,
          runSpacing: 8,
          children: <Widget>[
            for (final child in children)
              SizedBox(width: itemWidth, child: child),
          ],
        );
      },
    );
  }
}
