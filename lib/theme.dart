import 'package:flutter/material.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'constants.dart';

class AppTheme {
  static final mode = ValueNotifier(ThemeMode.light);

  static Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    mode.value = prefs.getBool('dark_mode') == true ? ThemeMode.dark : ThemeMode.light;
  }

  static Future<void> setDark(bool enabled) async {
    mode.value = enabled ? ThemeMode.dark : ThemeMode.light;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dark_mode', enabled);
  }

  static final darkTheme = ThemeData(
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: kAccentColor,
      brightness: Brightness.dark,
      surface: const Color(0xFF192434),
      onSurface: const Color(0xFFF2F6FC),
      onSurfaceVariant: const Color(0xFFCBD8EA),
      outline: const Color(0xFF8295B0),
      primary: const Color(0xFFA7C9FF),
    ),
    scaffoldBackgroundColor: const Color(0xFF0F1723),
    fontFamily: 'Muli',
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Color(0xFF304563),
      contentTextStyle: TextStyle(color: Colors.white, fontFamily: 'Muli', fontSize: 14),
      actionTextColor: Color(0xFFFFDF98),
      closeIconColor: Colors.white,
    ),
    chipTheme: const ChipThemeData(
      checkmarkColor: Colors.white,
      selectedColor: Color(0xFF285BA5),
      secondarySelectedColor: Color(0xFF285BA5),
      secondaryLabelStyle: TextStyle(color: Colors.white),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      floatingLabelBehavior: FloatingLabelBehavior.always,
      hintStyle: TextStyle(color: Color(0xFFB7C6DB)),
      labelStyle: TextStyle(color: Color(0xFFD3DEEF)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        borderSide: BorderSide(color: Color(0xFF8295B0)),
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF285BA5), foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFF35465D),
        disabledForegroundColor: const Color(0xFFD2DCE9),
        minimumSize: const Size(88, 48),
      ),
    ),
  );

  static ThemeData lightTheme(BuildContext context) {
    return ThemeData(
      scaffoldBackgroundColor: Colors.white,
      fontFamily: "Muli",
      appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          elevation: 0,
          iconTheme: IconThemeData(color: Colors.black),
          titleTextStyle: TextStyle(color: Colors.black)),
      textTheme: const TextTheme(
        bodyLarge: TextStyle(color: kTextColor),
        bodyMedium: TextStyle(color: kTextColor),
        bodySmall: TextStyle(color: kTextColor),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        floatingLabelBehavior: FloatingLabelBehavior.always,
        contentPadding: EdgeInsets.symmetric(horizontal: 42, vertical: 20),
        enabledBorder: outlineInputBorder,
        focusedBorder: outlineInputBorder,
        border: outlineInputBorder,
      ),
      visualDensity: VisualDensity.adaptivePlatformDensity,
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: kPrimaryColor,
          foregroundColor: Colors.white,
          minimumSize: const Size(88, 48),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
          ),
        ),
      ),
    );
  }
}

const OutlineInputBorder outlineInputBorder = OutlineInputBorder(
  borderRadius: BorderRadius.all(Radius.circular(28)),
  borderSide: BorderSide(color: kTextColor),
  gapPadding: 10,
);
