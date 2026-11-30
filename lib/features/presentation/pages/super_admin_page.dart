import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/egymt_widgets.dart';
import 'package:self_host_group_chat_app/features/presentation/widgets/theme/style.dart';

/// First-stage admin dashboard: verifies the protected admin record again
/// before showing the administration area. Privileged operations are added
/// separately with server/rules enforcement; this page does not expose DMs.
class SuperAdminPage extends StatelessWidget {
  final String currentUid;

  const SuperAdminPage({Key? key, required this.currentUid}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final adminRef = FirebaseFirestore.instance.collection('adminUsers').doc(currentUid);

    return Scaffold(
      appBar: AppBar(
        title: Text(isArabic ? 'لوحة تحكم الأدمن' : 'Super Admin Dashboard'),
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: adminRef.snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text(
                isArabic ? 'تعذر التحقق من صلاحيات الأدمن' : 'Could not verify administrator access',
                style: TextStyle(color: egText),
              ),
            );
          }
          if (!snapshot.hasData) {
            return EgymtLoading();
          }
          if (snapshot.data?.data()?['role'] != 'superadmin') {
            return Center(
              child: Text(
                isArabic ? 'ليس لديك صلاحية الوصول إلى هذه الصفحة' : 'You are not authorized to view this page',
                style: TextStyle(color: egText),
                textAlign: TextAlign.center,
              ),
            );
          }

          return ListView(
            padding: EdgeInsets.all(20),
            children: [
              EgymtCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(Icons.admin_panel_settings_outlined, color: egOrange, size: 42),
                    SizedBox(height: 12),
                    Text(
                      isArabic ? 'تم التحقق من صلاحية Super Admin' : 'Super Admin verified',
                      style: TextStyle(color: egText, fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    SizedBox(height: 8),
                    SelectableText(
                      currentUid,
                      style: TextStyle(color: egMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 18),
              EgymtCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isArabic ? 'إدارة المستخدمين والمجموعات والبلاغات' : 'Users, groups and reports',
                      style: TextStyle(color: egText, fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    SizedBox(height: 8),
                    Text(
                      isArabic
                          ? 'هذه هي المرحلة الأولى: تم ربط هوية الأدمن. سنضيف أدوات الإدارة بعد تجهيز صلاحيات آمنة لكل عملية. لا تتوفر هنا إمكانية الاطلاع على المحادثات الخاصة.'
                          : 'This is the first stage: administrator identity is connected. Moderation tools will be added with secure authorization for each operation. Private conversations are not accessible here.',
                      style: TextStyle(color: egMuted, height: 1.5),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
