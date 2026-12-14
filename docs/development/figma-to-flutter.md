# Figma to Flutter

## Design Source of Truth

Figma is the source of truth for all visual designs. Flutter code is the implementation; Figma design is the specification.

## Design Tokens

Design tokens are centralized in:

- `lib/src/design/tokens/app_colors.dart` — color palette.
- `lib/src/design/theme/app_theme.dart` — `ThemeData` configuration.

When deploying a new component, **always use tokens** instead of hardcoded values:

```dart
// ✅ Correct
color: AppColors.primary,
style: Theme.of(context).textTheme.bodyLarge,

// ❌ Incorrect
color: Color(0xFF00897B),
fontSize: 16,
```

## Recommended Deployment Flow

1. **Extract tokens in Figma Dev Mode** — colors, font, spacing, borders.
2. **Update `app_colors.dart` and `app_theme.dart`** if there are new values.
3. **Reuse existing shared widgets first** — check `lib/src/shared/widgets/` before creating new components.
4. **Implement the screen** using shared widgets, `AdaptiveLayout` / `AdaptiveContent` / `AdaptiveTextScale`, and theme tokens.
5. **Validate on multiple sizes** — test on at least two screen sizes (small phone and tablet) and with `200%` text scaling.

## Existing Shared Widgets

Before creating a new widget, check `lib/src/shared/widgets/`:

| File | Main widgets / helpers | Usage |
|---|---|---|
| `adaptive_layout.dart` | `AdaptiveLayout`, `AdaptiveContent`, `AdaptiveTextScale` | Responsive breakpoints (`600`, `840`, `1024` dp), centered max-width content, and tablet text scaling |
| `discard_changes_dialog.dart` | `confirmDiscardChanges` | Confirmation dialog before discarding unsaved form or sheet edits |
| `form_widgets.dart` | `LabeledTextField` | Accessible form fields and inputs |
| `hwb_async_state_view.dart` | `HwbAsyncStateView` | Standard loading, empty, and error views |
| `hwb_detail_row.dart` | `HwbDetailRow` | Label-value rows for clinical and administrative details |
| `hwb_logo.dart` | `HwbLogo` | App logo |
| `hwb_screen_header.dart` | `HwbScreenHeader` | Shared screen top header |
| `locale_switcher.dart` | `LocaleSwitcher` | Accessible `ES / EN` language switcher |

## Sheets and Modals

The project uses modal bottom sheets (`showModalBottomSheet` with `isScrollControlled: true`) for inline editing, padded with `SafeArea` and `MediaQuery.viewInsetsOf(context).bottom` and guarded with `confirmDiscardChanges` from `discard_changes_dialog.dart`:

```dart
showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: MiFormulario(),
    ),
  ),
);
```

## Using Figma MCP

If you have Figma's MCP set up in your environment, you can provide a Figma URL and node ID to extract the design context directly and translate it into Flutter components aligned with the conventions of this repository.