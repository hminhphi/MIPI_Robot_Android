import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class AdsService {
  AdsService._();

  static final AdsService instance = AdsService._();

  InterstitialAd? _interstitial;
  bool _isLoading = false;
  DateTime? _lastShownAt;

  // Debug uses Google-provided test ad unit ids.
  // Release uses your real ad unit ids.
  static const String _testInterstitialUnitIdAndroid = 'ca-app-pub-3940256099942544/1033173712';
  static const String _prodInterstitialUnitIdAndroid = 'ca-app-pub-4789778710572732/2768141209';

  String get _interstitialUnitId {
    // Keep it simple: this repo is currently Android-focused.
    return kReleaseMode ? _prodInterstitialUnitIdAndroid : _testInterstitialUnitIdAndroid;
  }

  Future<void> preloadInterstitial() async {
    if (_interstitial != null || _isLoading) return;

    _isLoading = true;
    final completer = Completer<void>();

    await InterstitialAd.load(
      adUnitId: _interstitialUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitial = ad;
          _isLoading = false;
          completer.complete();
        },
        onAdFailedToLoad: (error) {
          _interstitial = null;
          _isLoading = false;
          if (!completer.isCompleted) completer.complete();
          if (kDebugMode) {
            debugPrint('Interstitial failed to load: $error');
          }
        },
      ),
    );

    return completer.future;
  }

  Future<void> showInterstitialIfAvailable({Duration minInterval = const Duration(seconds: 30)}) async {
    // Don’t spam ads.
    final last = _lastShownAt;
    if (last != null && DateTime.now().difference(last) < minInterval) {
      return;
    }

    var ad = _interstitial;
    if (ad == null) {
      await preloadInterstitial();
      ad = _interstitial;
      if (ad == null) return;
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _interstitial = null;
        preloadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _interstitial = null;
        preloadInterstitial();
        if (kDebugMode) {
          debugPrint('Interstitial failed to show: $error');
        }
      },
    );

    _lastShownAt = DateTime.now();
    ad.show();
  }
}
