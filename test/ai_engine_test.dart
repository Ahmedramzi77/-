import 'package:flutter_test/flutter_test.dart';

import 'package:alyousifi_net/core/utils.dart';
import 'package:alyousifi_net/models/models.dart';
import 'package:alyousifi_net/services/ai_engine.dart';

void main() {
  AppUser makeUser({
    String role = Roles.pos,
    String region = 'north',
    String currency = 'old_yer',
    double balance = 5000,
    Map<String, bool> adminPerms = const {},
  }) =>
      AppUser(
        id: 'u1',
        name: 'أحمد اليوسفي',
        username: 'ahmed',
        phone: '777000111',
        address: 'صنعاء',
        activity: 'محل',
        docType: 'بطاقة شخصية',
        role: role,
        status: UserStatus.active,
        parentId: null,
        parentName: null,
        accountNumber: 1001,
        balance: balance,
        commissionRate: 1.5,
        permissions: const {},
        adminPerms: adminPerms,
        createdAt: null,
        region: region,
        currency: currency,
      );

  group('محرك الذكاء الاصطناعي المحلي بدون إنترنت (AlYousifiAiEngine)', () {
    test('حساب تحويل العملة بالمعامل الافتراضي والديناميكي والأرقام الهندية', () {
      final resDefault = AlYousifiAiEngine.answer(
        'احسب تحويل 1000 قديم إلى جديد',
        ctx: const AiOfflineContext(conversionRate: 2.96),
      );
      expect('${resDefault['reply']}', contains('2,960'));
      expect(resDefault['offline'], isTrue);

      final resCustom = AlYousifiAiEngine.answer(
        'حول ٥٠٠',
        ctx: const AiOfflineContext(conversionRate: 3.10),
      );
      expect('${resCustom['reply']}', contains('1,550'));
    });

    test('علاقة سبأفون 1:10 YOO وقاعدة باقات YOO الموحدة للجنوب فقط', () {
      final res = AlYousifiAiEngine.answer(
        'أسعار سبأفون وYOO بكم 10 وحدات',
        ctx: const AiOfflineContext(conversionRate: 2.96),
      );
      expect('${res['reply']}', contains('1 سبأفون = 10 YOO'));
      expect('${res['reply']}', contains('121'));
      expect('${res['reply']}', contains('للأرقام الجنوبية فقط'));
    });

    test('قواعد يمن موبايل والبوابات ومنع بوابة الجنوب للرقم الشمالي', () {
      final res = AlYousifiAiEngine.answer(
        'شروط تسديد يمن موبايل',
        ctx: const AiOfflineContext(conversionRate: 2.96),
      );
      expect('${res['reply']}', contains('متطابق في الشمال والجنوب'));
      expect('${res['reply']}', contains('1 قديم = 2.96 جديد'));
      expect('${res['reply']}', contains('بوابة الشمال'));
    });

    test('الرصيد وتقييد العملة للمدير فقط بدون إمكانية التغيير من صاحب الحساب', () {
      final user = makeUser(balance: 3000, region: 'south', currency: 'new_yer');
      final res = AlYousifiAiEngine.answer(
        'كم معي رصيد وهل اقدر اغير العملة؟',
        ctx: AiOfflineContext(user: user, conversionRate: 2.96),
      );
      expect('${res['reply']}', contains('3,000'));
      expect('${res['reply']}', contains('ريال جديد'));
      expect('${res['reply']}', contains('المدير فقط'));
    });

    test('عرض قنوات التغذية اليدوية ونسخ أرقام الحساب والمستلم بدون إنترنت', () {
      final res = AlYousifiAiEngine.answer(
        'وين احول تغذية الكريمي والحوالات؟',
        ctx: const AiOfflineContext(),
      );
      final copies = res['copy_items'] as List;
      expect(copies.isNotEmpty, isTrue);
      expect('${res['reply']}', contains('1590343'));
      expect('${res['reply']}', contains('طربوش'));
    });

    test('منع غير المدير من الاطلاع على تكلفة صنعاء كاش وصافي الأرباح', () {
      final posUser = makeUser(role: Roles.pos);
      final res = AlYousifiAiEngine.answer(
        'كم كلفنا في صنعاء كاش وكم استفدنا اليوم؟',
        ctx: AiOfflineContext(
          user: posUser,
          adminSummary: const {
            'total_sanaacash_cost': 9000,
            'total_sales': 10000,
            'net_profit': 1000,
            'profit_margin_pct': 10,
          },
        ),
      );
      expect('${res['reply']}', contains('الإدارة'));
      expect('${res['reply']}', isNot(contains('9,000')));
    });

    test('إظهار كلف صنعاء كاش وبكم بعناه وكم استفدنا للمدير من الكاش المحلي', () {
      final admin = makeUser(role: Roles.admin);
      final res = AlYousifiAiEngine.answer(
        'كم كلف في صنعاء كاش وبكم بعناه وكم استفدنا؟',
        ctx: AiOfflineContext(
          user: admin,
          adminSummary: const {
            'total_sanaacash_cost': 9200,
            'total_sales': 10000,
            'net_profit': 800,
            'profit_margin_pct': 8.0,
            'success_count': 12,
            'pending_count': 1,
          },
        ),
      );
      expect('${res['reply']}', contains('9,200'));
      expect('${res['reply']}', contains('10,000'));
      expect('${res['reply']}', contains('800'));
    });
  });
}
