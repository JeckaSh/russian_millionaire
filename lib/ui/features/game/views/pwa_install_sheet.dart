import 'package:flutter/material.dart';

import '../../../../data/services/pwa_install_service.dart';
import '../../../core/app_theme.dart';

Future<void> showPwaInstallGuideSheet(
  BuildContext context,
  PwaInstallService pwaService,
) async {
  if (pwaService.canPromptInstall) {
    final installed = await pwaService.promptInstall();
    if (installed && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Приложение «Русский Миллионер» установлено!'),
        ),
      );
      return;
    }
  }

  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Row(
                children: <Widget>[
                  Icon(Icons.install_mobile_rounded,
                      color: AppTheme.gold, size: 28),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Установка на смартфон (PWA)',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'Игра работает в полноэкранном режиме без адресной строки браузера и сохраняет партии на устройстве.',
                style: TextStyle(color: AppTheme.mutedText, height: 1.35),
              ),
              const SizedBox(height: 16),
              _buildPlatformCard(
                icon: Icons.phone_iphone_rounded,
                title: 'iPhone / iPad (Safari)',
                steps:
                    '1. Нажмите кнопку «Поделиться» (квадрат со стрелкой вверх).\n'
                    '2. Выберите пункт «На экран „Домой“».\n'
                    '3. Нажмите «Добавить» в правом верхнем углу.',
              ),
              const SizedBox(height: 10),
              _buildPlatformCard(
                icon: Icons.phone_android_rounded,
                title: 'Android (Chrome / Samsung / Яндекс)',
                steps:
                    '1. Откройте меню браузера (⋮ в углу экрана).\n'
                    '2. Нажмите «Установить приложение» или «Добавить на гл. экран».\n'
                    '3. Подтвердите установку ярлыка «Русский Миллионер».',
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Понятно'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Widget _buildPlatformCard({
  required IconData icon,
  required String title,
  required String steps,
}) {
  return Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppTheme.surfaceElevated,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Colors.white12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icon, color: AppTheme.goldLight, size: 24),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                steps,
                style: const TextStyle(
                  color: AppTheme.mutedText,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
