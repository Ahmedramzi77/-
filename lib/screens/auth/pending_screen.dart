import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../services/auth_service.dart';
import '../../widgets/common.dart';
import '../../widgets/doc_picker.dart';

/// تظهر للحساب غير الفعال: بانتظار الموافقة / مرفوض / موقوف.
class PendingScreen extends StatefulWidget {
  const PendingScreen({super.key});

  @override
  State<PendingScreen> createState() => _PendingScreenState();
}

class _PendingScreenState extends State<PendingScreen> {
  String _docType = docTypes.first;
  final _docNo = TextEditingController();
  Uint8List? _bytes;
  String _ext = 'jpg';

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final u = auth.user!;
    final color = UserStatus.color(u.status);
    final icon = switch (u.status) {
      UserStatus.pending => Icons.hourglass_top,
      UserStatus.rejected => Icons.cancel,
      _ => Icons.block,
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('حالة الحساب'),
        actions: [
          IconButton(
              onPressed: auth.signOut, icon: const Icon(Icons.logout))
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 20),
          Icon(icon, size: 90, color: color),
          const SizedBox(height: 14),
          Text(UserStatus.label(u.status),
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 24, fontWeight: FontWeight.w900, color: color)),
          const SizedBox(height: 10),
          Text('مرحباً ${u.name}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 14),
          if (u.isPending)
            const Text(
              'تم استلام طلبك وبياناتك ووثيقتك، وهي الآن قيد المراجعة من الإدارة. سيتفعّل حسابك تلقائياً بمجرد الموافقة.',
              textAlign: TextAlign.center,
              style: TextStyle(height: 1.7, color: AppColors.muted),
            ),
          if (u.status == UserStatus.suspended)
            const Text('تم إيقاف حسابك، تواصل مع الإدارة.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted)),
          if (u.status == UserStatus.rejected) ...[
            WhiteCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('سبب الرفض',
                      style: TextStyle(
                          fontWeight: FontWeight.w800, color: AppColors.danger)),
                  const SizedBox(height: 6),
                  Text(u.rejectionReason.isEmpty
                      ? 'الوثيقة غير واضحة أو غير صالحة'
                      : u.rejectionReason),
                ],
              ),
            ),
            const DividerTitle('إعادة إرسال الوثيقة'),
            DocTypeSelector(
                value: _docType, onChanged: (v) => setState(() => _docType = v)),
            AppField(controller: _docNo, label: 'رقم الوثيقة', icon: Icons.badge),
            DocPicker(onPicked: (b, e) {
              _bytes = b;
              _ext = e;
            }),
            ElevatedButton(
              onPressed: () async {
                if (_bytes == null || _docNo.text.trim().isEmpty) {
                  showMsg(context, 'أدخل رقم الوثيقة وأرفق صورة جديدة',
                      error: true);
                  return;
                }
                await runBusy(
                    context,
                    () => auth.resubmitDoc(
                        docType: _docType,
                        docNumber: toEnDigits(_docNo.text.trim()),
                        bytes: _bytes,
                        ext: _ext),
                    success: 'تم إعادة الإرسال للمراجعة');
              },
              child: const Text('إعادة الإرسال'),
            ),
          ],
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () => openWhatsApp(context,
                phone: auth.settings.whatsapp,
                message: 'السلام عليكم، أنا ${u.name} - رقم ${u.phone} أستفسر عن حالة حسابي في اليوسفي نت'),
            icon: const Icon(Icons.chat),
            label: const Text('تواصل مع الإدارة عبر واتساب'),
          ),
        ],
      ),
    );
  }
}
