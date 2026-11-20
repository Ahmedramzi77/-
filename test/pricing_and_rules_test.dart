import 'package:flutter_test/flutter_test.dart';

import 'package:alyousifi_net/core/pricing.dart';
import 'package:alyousifi_net/models/models.dart';

void main() {
  group('معامل تحويل الريال القديم إلى الريال الجديد', () {
    test('القيمة الافتراضية 2.96 واتجاه التحويل الصحيح (قديم × معامل = جديد)', () {
      const cfg = PricingConfig();
      expect(cfg.effectiveConversionRate, 2.96);
      expect(cfg.oldToNew(100), 296.0);
      expect(cfg.oldToNew(500), 1480.0);
      expect(cfg.oldToNew(1000), 2960.0);
      expect(cfg.oldToNew(5000), 14800.0);
      expect(cfg.oldToNew(10000), 29600.0);
    });

    test('قراءة معامل التحويل الديناميكي من ExchangeRates وتطبيقه بدون تحويل مزدوج', () {
      final cfg = PricingConfig.fromRates([
        ExchangeRate(
          id: 'old_to_new_rate',
          regionName: 'system',
          currency: 'OLD_TO_NEW',
          buyRate: 3.10,
          sellRate: 3.10,
        ),
        ExchangeRate(
          id: 'south_gateway_ratio',
          regionName: 'south',
          currency: 'GATEWAY_RATIO',
          buyRate: 2.96,
          sellRate: 2.96,
        ),
      ]);
      expect(cfg.effectiveConversionRate, 3.10);
      expect(cfg.oldToNew(100), 310.0);
      expect(cfg.offerPriceFor(1000, accountRegion: 'south'), 3100.0);
      expect(cfg.offerPriceFor(1000, accountRegion: 'north'), 1000.0);
    });
  });

  group('علاقة سبأفون وYOO (1 سبأفون = 10 YOO)', () {
    test('سعر وحدة سبأفون 12.10 قديم دون مضاعفة مزدوجة', () {
      const cfg = PricingConfig();
      expect(PricingConfig.youUnitBaseOld, 1.21);
      expect(PricingConfig.sabafonUnitBaseOld, 12.10);

      // حساب شمال: 10 وحدات سبأفون = 121 ريال قديم (بدون مضاعفة)
      expect(
        cfg.customAmountFor(
          amount: 10,
          providerId: 'sabafon',
          northGateway: true,
          userCurrency: 'old_yer',
          unitMode: true,
        ),
        121.0,
      );

      // حساب جنوب: 10 وحدات سبأفون = 121 × 2.96 = 358.16 ريال جديد
      expect(
        cfg.customAmountFor(
          amount: 10,
          providerId: 'sabafon',
          northGateway: false,
          userCurrency: 'new_yer',
          unitMode: true,
        ),
        358.16,
      );
    });
  });

  group('باقات YOO السعر الموحد (للجنوب فقط)', () {
    final unifiedPkg = Package(
      id: 'sc_you_1020857',
      providerId: 'you',
      name: 'باقة السعر الموحد سوا 300 الشهرية',
      category: 'باقات يو السعر الموحد للجنوب فقط',
      description: 'باقة يو السعر الموحد',
      price: 2904,
      southPrice: 2904,
      operatorCode: '1020857',
      regionTarget: 'south',
      active: true,
    );

    test('تُرفض لرقم شمال وتُقبل لرقم جنوب', () {
      final northNumDecision = SmartGatewayRouter.resolve(
        accountRegion: 'south',
        providerId: 'you',
        numberRegion: 'north',
        pkg: unifiedPkg,
      );
      expect(northNumDecision.allowed, isFalse);

      final southNumDecision = SmartGatewayRouter.resolve(
        accountRegion: 'south',
        providerId: 'you',
        numberRegion: 'south',
        pkg: unifiedPkg,
      );
      expect(southNumDecision.allowed, isTrue);
      expect(southNumDecision.appliesConversion, isFalse);
      expect(
        const PricingConfig().packagePriceFor(
          unifiedPkg,
          accountRegion: 'south',
          gatewayRegion: 'south',
        ),
        2904.0,
      );
    });
  });

  group('يمن موبايل وقواعد المنطقة والتوجيه', () {
    final ymPkg = Package(
      id: 'ym_pkg_1',
      providerId: 'yemen_mobile',
      name: 'مزايا الشهرية',
      category: 'مزايا',
      description: 'مزايا الشهرية',
      price: 1500,
      southPrice: 1500,
      operatorCode: 'ym_mzy',
      active: true,
    );

    test('السعر متطابق في الجنوب والشمال، ويُضرب بـ 2.96 فقط عند استخدام حساب الجنوب للبوابة الشمالية', () {
      const cfg = PricingConfig();
      expect(
        cfg.packagePriceFor(ymPkg, accountRegion: 'north', gatewayRegion: 'north'),
        1500.0,
      );
      expect(
        cfg.packagePriceFor(ymPkg, accountRegion: 'south', gatewayRegion: 'south'),
        1500.0,
      );
      expect(
        cfg.packagePriceFor(ymPkg, accountRegion: 'south', gatewayRegion: 'north'),
        4440.0,
      );
    });

    test('منع تسديد رقم يمن موبايل شمال عبر بوابة الجنوب بالرسالة الدقيقة', () {
      final blocked = SmartGatewayRouter.resolve(
        accountRegion: 'south',
        providerId: 'yemen_mobile',
        numberRegion: 'north',
        requestedGatewayRegion: 'south',
        pkg: ymPkg,
      );
      expect(blocked.allowed, isFalse);
      expect(
        blocked.blockReason,
        'هذا الرقم تابع للشمال، لا يمكن تسديده عبر بوابة الجنوب. يرجى استخدام بوابة الشمال.',
      );

      // يُسمح لحساب الجنوب باستخدام بوابة الشمال لنفس الرقم
      final allowedNorthGw = SmartGatewayRouter.resolve(
        accountRegion: 'south',
        providerId: 'yemen_mobile',
        numberRegion: 'north',
        requestedGatewayRegion: 'north',
        pkg: ymPkg,
      );
      expect(allowedNorthGw.allowed, isTrue);
      expect(allowedNorthGw.gatewayProfile, 'north');
      expect(allowedNorthGw.appliesConversion, isTrue);
      expect(allowedNorthGw.effectiveRate, 2.96);
    });

    test('حساب الشمال مقفل على بوابة الشمال دائماً ولا يتضاعف سعره', () {
      final decision = SmartGatewayRouter.resolve(
        accountRegion: 'north',
        providerId: 'sabafon',
        numberRegion: 'north',
        requestedGatewayRegion: 'south', // محاولة طلب بوابة الجنوب
      );
      expect(decision.gatewayRegion, 'north');
      expect(decision.gatewayProfile, 'north');
      expect(decision.appliesConversion, isFalse);
      expect(decision.effectiveRate, 1.0);
    });
  });
}
