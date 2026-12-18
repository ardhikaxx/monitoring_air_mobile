class WaterQualityComparison {
  final double turbidityInlet;
  final double turbidityOutlet;
  final double phInlet;
  final double phOutlet;
  final double tempInlet;
  final double tempOutlet;
  final double flowRate;
  final bool isTurbidityValid;
  final bool isPhValid;
  final bool isTempValid;

  WaterQualityComparison({
    required this.turbidityInlet,
    required this.turbidityOutlet,
    required this.phInlet,
    required this.phOutlet,
    required this.tempInlet,
    required this.tempOutlet,
    required this.flowRate,
    this.isTurbidityValid = true,
    this.isPhValid = true,
    this.isTempValid = true,
  });

  // Calculate turbidity reduction percentage safely
  double get turbidityReductionPercent {
    if (!isTurbidityValid || turbidityInlet <= 0) return 0.0;
    final reduction = ((turbidityInlet - turbidityOutlet) / turbidityInlet) * 100;
    return reduction.clamp(0.0, 100.0);
  }

  // pH delta
  double get phDelta => phOutlet - phInlet;

  // Temperature delta
  double get tempDelta => tempOutlet - tempInlet;

  String get turbiditySummary {
    if (!isTurbidityValid) {
      return 'Data kekeruhan inlet/outlet belum valid atau sensor belum terdeteksi. Kelayakan air konsumsi tetap memerlukan uji laboratorium.';
    }
    if (turbidityOutlet <= 5.0) {
      return 'Kekeruhan berkurang (${turbidityReductionPercent.toStringAsFixed(1)}%). Catatan: kelayakan air konsumsi tetap membutuhkan uji laboratorium.';
    } else if (turbidityOutlet <= 25.0) {
      return 'Kekeruhan berkurang (${turbidityReductionPercent.toStringAsFixed(1)}%). Nilai outlet masih di atas ambang ideal.';
    } else {
      return 'Efisiensi penurunan kekeruhan rendah (${turbidityReductionPercent.toStringAsFixed(1)}%). Periksa media filter atau lakukan backwash.';
    }
  }

  String get phSummary {
    if (!isPhValid) {
      return 'Data pH inlet/outlet belum tersedia atau sensor belum terdeteksi.';
    }
    return 'Selisih pH outlet terhadap inlet sebesar ${phDelta >= 0 ? "+" : ""}${phDelta.toStringAsFixed(2)} pH (Outlet: ${phOutlet.toStringAsFixed(2)} pH).';
  }

  String get tempSummary {
    final diff = tempDelta.abs();
    if (diff <= 1.5) {
      return 'Suhu air stabil ($tempOutlet°C) dengan selisih normal pasca melewati media filter.';
    } else {
      return 'Terdapat fluktuasi suhu sebesar ${tempDelta > 0 ? "+" : ""}${tempDelta.toStringAsFixed(1)}°C pada tahapan pengolahan.';
    }
  }
}
