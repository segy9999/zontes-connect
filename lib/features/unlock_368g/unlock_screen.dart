import 'package:flutter/material.dart';

class Unlock368Screen extends StatelessWidget {
  const Unlock368Screen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Unlock 368G V1')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            Text(
              'الخطوات (من توثيق NConnect):',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 12),
            Text('1. اتصال Wi‑Fi الشاشة ZT_… عبر التطبيق.'),
            Text('2. على الشاشة: SET → Menu → Interface → الصفحة 4 (City).'),
            Text('3. تأكد من استقرار Wi‑Fi ثم اضغط Unlock (~15 ث، لا تطفئ أثناء الشحن).'),
            Text('4. أطفئ الاشتعال 5 ثوانٍ ثم شغّل من جديد.'),
            SizedBox(height: 16),
            Text(
              'زر Unlock هنا يرسل الطلب الحقيقي بعد تنفيذ ZontesUnlockClient من تحليل الشبكة.',
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('stub — أضف unlock_client.dart')),
          );
        },
        label: const Text('Unlock الدراجة'),
        icon: const Icon(Icons.lock_open),
      ),
    );
  }
}