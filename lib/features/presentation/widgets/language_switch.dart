import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:self_host_group_chat_app/features/presentation/cubit/locale/locale_cubit.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';
import 'package:self_host_group_chat_app/l10n/l10n_texts.dart';

/// Two-option language chooser (English / Arabic). The language names are always written
/// in their own language, so they stay readable whatever language is active.
class LanguageSwitch extends StatelessWidget {
  final ValueChanged<String> onSelected;

  const LanguageSwitch({Key? key, required this.onSelected}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<LocaleCubit, Locale>(
      builder: (context, locale) {
        Widget option(String code, String label) {
          final selected = locale.languageCode == code;
          return GestureDetector(
            onTap: selected ? null : () => onSelected(code),
            child: AnimatedContainer(
              duration: Duration(milliseconds: 180),
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: selected ? egOrange : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.black : egMuted,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          );
        }

        return Container(
          padding: EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: egSurface,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: egBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              option('en', l10n.languageEnglish),
              option('ar', l10n.languageArabic),
            ],
          ),
        );
      },
    );
  }
}
