import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:zontes_connect/core/i18n/zc_i18n.dart';
import 'package:zontes_connect/core/theme/zc_theme.dart';
import 'package:zontes_connect/features/dashboard/dash_preview.dart';
import 'package:zontes_connect/features/gauges/gauge_screen.dart';
import 'package:zontes_connect/services/scooter_remote.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = ZcLang.of(context);
    final remote = RemoteScope.of(context);
    return Scaffold(
      backgroundColor: ZcColors.bg,
      appBar: AppBar(title: Text(lang.t('dashPage'))),
      body: ListenableBuilder(
        listenable: remote,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SizedBox(
                height: 180,
                child: DashPreview(
                  style: remote.dash,
                  selected: true,
                  compact: false,
                  photoPath: remote.photoPath,
                  photoScale: remote.photoScale,
                ),
              ),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.8,
                children: [
                  for (final style in DashStyle.values)
                    DashPreview(
                      style: style,
                      selected: remote.dash == style,
                      compact: false,
                      photoPath: remote.photoPath,
                      photoScale: remote.photoScale,
                      onTap: () => remote.setDash(style),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(lang.t('photoScale'), style: const TextStyle(color: ZcColors.sub)),
              Slider(
                value: remote.photoScale.clamp(1, 1.8),
                min: 1,
                max: 1.8,
                activeColor: ZcColors.cyan,
                onChanged: remote.setScale,
              ),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        final file = await ImagePicker().pickImage(source: ImageSource.gallery);
                        if (file == null) return;
                        await remote.setPhoto(file.path);
                      },
                      icon: const Icon(Icons.photo_library_outlined),
                      label: Text(remote.photoPath == null ? lang.t('photoPick') : lang.t('photoReplace')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: remote.photoPath == null ? null : () => remote.setPhoto(null),
                    icon: const Icon(Icons.delete_outline, color: ZcColors.sub),
                    tooltip: lang.t('photoRemove'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GaugeScreen())),
                child: Text(lang.t('clusterThemes')),
              ),
            ],
          );
        },
      ),
    );
  }
}
