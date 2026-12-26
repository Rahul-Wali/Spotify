import 'package:material_ui/material_ui.dart';

const mint = Color(0xff27c98a);
const muted = Color(0xffb3b3b3);
const panel = Color(0xff202020);
const raised = Color(0xff242424);
const ink = Color(0xff121212);
const danger = Color(0xffe74c3c);
ThemeData pulseTheme() => ThemeData(
  useMaterial3: true,
  brightness: Brightness.dark,
  scaffoldBackgroundColor: ink,
  colorScheme: const ColorScheme.dark(
    primary: mint,
    onPrimary: ink,
    secondary: mint,
    surface: Color(0xff181818),
    onSurface: Colors.white,
    error: danger,
  ),
  dividerColor: const Color(0xff333333),
  splashFactory: InkSparkle.splashFactory,
  appBarTheme: const AppBarTheme(
    backgroundColor: ink,
    surfaceTintColor: Colors.transparent,
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: raised,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide.none,
    ),
  ),
);
