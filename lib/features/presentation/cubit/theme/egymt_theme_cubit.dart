import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';

class EgymtThemeCubit extends Cubit<EgymtThemeChoice> {
  static const String _storageKey = 'egymt_color_theme';

  EgymtThemeCubit() : super(EgymtPalette.current);

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_storageKey);
    final choice = EgymtThemeChoice.values.firstWhere(
      (item) => item.name == saved,
      orElse: () => EgymtThemeChoice.orange,
    );
    EgymtPalette.current = choice;
    emit(choice);
  }

  Future<void> setTheme(EgymtThemeChoice choice) async {
    if (state == choice) return;
    EgymtPalette.current = choice;
    emit(choice);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, choice.name);
  }
}
