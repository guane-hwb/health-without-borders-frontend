// lib/src/shared/widgets/locale_switcher.dart

import 'package:flutter/material.dart';
import '../../core/i18n/app_strings.dart';
import '../../design/tokens/app_colors.dart';

class LocaleSwitcher extends StatelessWidget {
  const LocaleSwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    final loc = AppLocale.of(context);
    final locale = loc.locale;
    final isEs = locale == 'es';

    return Semantics(
      button: true,
      label: isEs ? 'Cambiar idioma a inglés' : 'Switch language to Spanish',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => loc.setLocale(isEs ? 'en' : 'es'),
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: ['es', 'en'].map((lang) {
                  final selected = locale == lang;
                  return Container(
                    margin: const EdgeInsets.only(left: 2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? Colors.white.withValues(alpha: 0.95)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      lang.toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: selected ? AppColors.primary : AppColors.white,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
