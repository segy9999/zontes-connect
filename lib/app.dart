import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/home/home_screen.dart';

class ZontesConnectApp extends StatelessWidget {
  const ZontesConnectApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Zontes E368',
      debugShowCheckedModeBanner: false,
      theme: zcTheme(),
      builder: (context, child) {
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const HomeScreen(),
    );
  }
}
