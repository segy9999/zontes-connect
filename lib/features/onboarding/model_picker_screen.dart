import 'package:flutter/material.dart';
import 'package:zontes_connect/core/models/zontes_model.dart';

class ModelPickerScreen extends StatelessWidget {
  const ModelPickerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('طراز Zontes')),
      body: ListView(
        children: [
          for (final id in ZontesModelId.values)
            ListTile(
              title: Text(id.label),
              subtitle: id.supportsHandlebarUnlock
                  ? const Text('يدعم Unlock + أزرار SET/MOD')
                  : null,
              onTap: () => Navigator.of(context).pop(id),
            ),
        ],
      ),
    );
  }
}