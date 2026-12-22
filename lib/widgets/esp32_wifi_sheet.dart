import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../core/constants/app_colors.dart';
import '../providers/sensor_simulation_provider.dart';
import '../services/esp32_wifi_provisioning_service.dart';
import '../services/firebase_iot_service.dart';
import 'app_logo.dart';

class Esp32WifiSheet extends StatefulWidget {
  final Esp32WifiProvisioningService? provisioningService;

  const Esp32WifiSheet({
    super.key,
    this.provisioningService,
  });

  @override
  State<Esp32WifiSheet> createState() => _Esp32WifiSheetState();
}

class _Esp32WifiSheetState extends State<Esp32WifiSheet> {
  late final Esp32WifiProvisioningService _provisioningService;
  late final bool _ownsService;

  final _formKey = GlobalKey<FormState>();
  final _ssidCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _baseUrlCtrl = TextEditingController(
    text: Esp32WifiProvisioningService.defaultApBaseUrl,
  );

  int _selectedMode = 0; // 0 = Via Firebase (Online), 1 = Mode Setup AP (192.168.4.1)
  bool _userSelectedTab = false;
  bool _obscurePass = true;
  bool _isSending = false;
  bool _isLocalScanning = false;

  Esp32LocalStatus? _localStatus;
  List<WifiNetworkItem> _localNetworks = const [];
  String? _feedbackMessage;
  bool _feedbackIsError = false;
  bool _initializedTab = false;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.provisioningService == null;
    _provisioningService =
        widget.provisioningService ?? Esp32WifiProvisioningService();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = context.watch<SensorSimulationProvider>();
    if (!_initializedTab) {
      // Jika ESP32 belum online di Firebase, buka tab Setup AP secara default
      _selectedMode = provider.isEsp32Online ? 0 : 1;
      _initializedTab = true;
      if (_selectedMode == 1) {
        _autoScanIfOnEsp32Ap();
      }
    } else if (!_userSelectedTab && provider.isEsp32Online && _selectedMode == 1) {
      // Jika status online Firebase masuk sesaat setelah sheet terbuka, otomatis pindah ke tab Firebase
      _selectedMode = 0;
    }
  }

  Future<void> _autoScanIfOnEsp32Ap() async {
    final onAp = await _provisioningService.isConnectedToSetupAp();
    if (mounted && onAp && !_isLocalScanning) {
      await _scanLocalAp();
    }
  }

  @override
  void dispose() {
    _ssidCtrl.dispose();
    _passCtrl.dispose();
    _baseUrlCtrl.dispose();
    if (_ownsService) {
      _provisioningService.dispose();
    }
    super.dispose();
  }

  Future<void> _scanLocalAp() async {
    setState(() {
      _isLocalScanning = true;
      _feedbackMessage = null;
      _feedbackIsError = false;
    });

    try {
      final baseUrl = _baseUrlCtrl.text.trim();
      final status = await _provisioningService.fetchStatus(baseUrl: baseUrl);
      final nets = await _provisioningService.scanNearbyWifi(baseUrl: baseUrl);
      if (!mounted) return;
      setState(() {
        _localStatus = status;
        _localNetworks = nets;
        _isLocalScanning = false;
        _feedbackMessage = nets.isEmpty
            ? 'ESP32 terhubung (${status.mode}), tetapi tidak ada jaringan Wi-Fi terdeteksi.'
            : 'Ditemukan ${nets.length} jaringan Wi-Fi di sekitar ESP32.';
        _feedbackIsError = false;
      });
    } catch (e) {
      final onAp = await _provisioningService.isConnectedToSetupAp();
      if (!mounted) return;
      setState(() {
        _isLocalScanning = false;
        _feedbackMessage = onAp
            ? 'HP sudah terhubung ke hotspot ESP32, tetapi gagal mengakses ${_baseUrlCtrl.text.trim()}. '
                'Matikan Data Seluler (4G/5G) sementara atau pilih "Tetap terhubung" pada notifikasi Wi-Fi, lalu coba lagi.'
            : 'HP belum terhubung ke Wi-Fi "${Esp32WifiProvisioningService.setupApSsid}". '
                'Silakan hubungkan Wi-Fi HP ke "${Esp32WifiProvisioningService.setupApSsid}" terlebih dahulu.';
        _feedbackIsError = true;
      });
    }
  }

  Future<void> _submitWifiConfig() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final ssid = _ssidCtrl.text.trim();
    final password = _passCtrl.text;

    setState(() {
      _isSending = true;
      _feedbackMessage = null;
      _feedbackIsError = false;
    });

    if (_selectedMode == 0) {
      // Mode Online via Firebase RTDB
      final provider = context.read<SensorSimulationProvider>();
      final ok = await provider.sendEsp32WifiConfig(
        ssid: ssid,
        password: password,
      );
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _feedbackMessage = ok
            ? 'Perintah ganti Wi-Fi ke "$ssid" dikirim ke Firebase. Menunggu respons ESP32...'
            : (provider.firebaseError ?? 'Gagal mengirim konfigurasi Wi-Fi ke Firebase.');
        _feedbackIsError = !ok;
      });
    } else {
      // Mode Setup AP (http://192.168.4.1)
      final baseUrl = _baseUrlCtrl.text.trim();
      try {
        final res = await _provisioningService.configureWifi(
          ssid: ssid,
          password: password,
          baseUrl: baseUrl,
        );
        if (!mounted) return;
        setState(() {
          _feedbackMessage = res.message.isNotEmpty
              ? res.message
              : 'Konfigurasi dikirim. Memeriksa status koneksi ESP32...';
          _feedbackIsError = !res.ok;
        });

        if (res.ok) {
          await _pollLocalConnectionResult(baseUrl, ssid);
        } else if (mounted) {
          setState(() => _isSending = false);
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _isSending = false;
          _feedbackMessage =
              'Gagal mengirim ke ESP32 ($baseUrl). Pastikan HP terhubung ke "${Esp32WifiProvisioningService.setupApSsid}".';
          _feedbackIsError = true;
        });
      }
    }
  }

  Future<void> _resetEsp32Wifi() async {
    setState(() {
      _isSending = true;
      _feedbackMessage = null;
      _feedbackIsError = false;
    });
    if (_selectedMode == 0) {
      final provider = context.read<SensorSimulationProvider>();
      final ok = await provider.requestEsp32WifiReset();
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _feedbackMessage = ok
            ? 'Perintah reset Wi-Fi dikirim. ESP32 akan memancarkan hotspot "${Esp32WifiProvisioningService.setupApSsid}".'
            : (provider.firebaseError ?? 'Gagal mengirim perintah reset Wi-Fi.');
        _feedbackIsError = !ok;
      });
    } else {
      try {
        final res = await _provisioningService.resetWifi(
          baseUrl: _baseUrlCtrl.text.trim(),
        );
        if (!mounted) return;
        setState(() {
          _isSending = false;
          _feedbackMessage = res.message.isNotEmpty
              ? res.message
              : 'Konfigurasi Wi-Fi ESP32 berhasil direset.';
          _feedbackIsError = !res.ok;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _isSending = false;
          _feedbackMessage = 'Gagal mereset Wi-Fi ESP32 melalui AP lokal.';
          _feedbackIsError = true;
        });
      }
    }
  }

  Future<void> _pollLocalConnectionResult(String baseUrl, String targetSsid) async {
    for (int i = 0; i < 10; i++) {
      await Future.delayed(const Duration(seconds: 2));
      if (!mounted) return;
      try {
        final status = await _provisioningService.fetchStatus(baseUrl: baseUrl);
        if (!mounted) return;
        setState(() => _localStatus = status);

        if (status.connected && status.ssid == targetSsid) {
          setState(() {
            _isSending = false;
            _feedbackMessage =
                'ESP32 berhasil terhubung ke "$targetSsid" (IP: ${status.ip})! '
                'Sekarang Anda dapat menghubungkan HP kembali ke Wi-Fi / internet normal.';
            _feedbackIsError = false;
          });
          return;
        }
        if (status.lastError.isNotEmpty) {
          setState(() {
            _isSending = false;
            _feedbackMessage = status.lastError;
            _feedbackIsError = true;
          });
          return;
        }
      } catch (_) {
        // ESP32 mungkin sedang berpindah channel/menutup AP setelah sukses
      }
    }

    if (!mounted) return;
    setState(() {
      _isSending = false;
      _feedbackMessage =
          'Konfigurasi "$targetSsid" telah dikirim ke ESP32. '
          'Jika Hotspot Setup hilang, artinya ESP32 sudah terhubung ke Wi-Fi baru — silakan kembalikan Wi-Fi HP Anda ke internet.';
      _feedbackIsError = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SensorSimulationProvider>();
    final espState = provider.esp32DeviceState;
    final isOnline = provider.isEsp32Online;
    final networks = _selectedMode == 0
        ? provider.scannedWifiNetworks
        : _localNetworks;
    final isScanning =
        _selectedMode == 0 ? provider.isScanningWifi : _isLocalScanning;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: AppColors.techBlue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.wifi_tethering_rounded,
                    color: AppColors.techBlue,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pengaturan Wi-Fi ESP32',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.navyBlue,
                        ),
                      ),
                      Text(
                        'ESP-32S DOIT 38-Pin • Pompa 1 (GPIO25), Pompa 2 (GPIO26), UV (GPIO18)',
                        style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AppLogo(
                  size: 24,
                  showBadge: true,
                  badgePadding: 5,
                  badgeBackgroundColor: AppColors.lightTechBlue,
                  badgeBorderColor: AppColors.techBlue.withValues(alpha: 0.2),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Mode Switcher
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderLight),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ModeTabButton(
                      label: 'Via Firebase (Online)',
                      icon: Icons.cloud_done_rounded,
                      selected: _selectedMode == 0,
                      onTap: () => setState(() {
                        _userSelectedTab = true;
                        _selectedMode = 0;
                        _feedbackMessage = null;
                      }),
                    ),
                  ),
                  Expanded(
                    child: _ModeTabButton(
                      label: 'Setup AP (192.168.4.1)',
                      icon: Icons.router_rounded,
                      selected: _selectedMode == 1,
                      onTap: () {
                        setState(() {
                          _userSelectedTab = true;
                          _selectedMode = 1;
                          _feedbackMessage = null;
                        });
                        _autoScanIfOnEsp32Ap();
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Status Card
                    _buildStatusCard(provider, espState, isOnline),
                    const SizedBox(height: 12),

                    if (provider.firebaseError != null && _selectedMode == 0) ...[
                      _buildBanner(
                        message: provider.firebaseError!.contains('permission-denied')
                            ? '${provider.firebaseError!}\nTip: Di Firebase Console > Realtime Database > Rules, pastikan izin baca/tulis aktif (mis. ".read": true, ".write": true untuk uji coba).'
                            : provider.firebaseError!,
                        isError: true,
                      ),
                      const SizedBox(height: 12),
                    ],

                    if (_selectedMode == 1) ...[
                      if (isOnline && espState != null) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.statusNormalBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.statusNormalBorder),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.cloud_done_rounded,
                                size: 18,
                                color: AppColors.statusNormal,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'ESP32 sudah online di Wi-Fi "${espState.ssid}". Gunakan tab "Via Firebase (Online)" untuk ganti Wi-Fi tanpa kabel/hotspot setup.',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.navyBlue,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () => setState(() {
                                  _userSelectedTab = true;
                                  _selectedMode = 0;
                                  _feedbackMessage = null;
                                }),
                                child: const Text(
                                  'Pindah',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      _buildApGuideCard(),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _baseUrlCtrl,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        decoration: InputDecoration(
                          labelText: 'Alamat IP ESP32 (Default Hotspot AP)',
                          labelStyle: const TextStyle(fontSize: 11),
                          prefixIcon: const Icon(Icons.lan_outlined, size: 18),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // Scan Wi-Fi Button
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: isScanning
                            ? null
                            : (_selectedMode == 0
                                ? provider.requestEsp32WifiScan
                                : _scanLocalAp),
                        icon: isScanning
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.wifi_find_rounded, size: 18),
                        label: Text(
                          isScanning
                              ? 'Memindai Wi-Fi di sekitar ESP32...'
                              : (_selectedMode == 0
                                  ? 'Scan Wi-Fi Sekitar via ESP32'
                                  : 'Cek ESP32 & Scan Wi-Fi Sekitar'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),

                    if (networks.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Pilih Jaringan Wi-Fi Terdeteksi:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.navyBlue,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        constraints: const BoxConstraints(maxHeight: 165),
                        child: Material(
                          color: AppColors.background,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: const BorderSide(color: AppColors.borderLight),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            itemCount: networks.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1, indent: 12, endIndent: 12),
                            itemBuilder: (ctx, idx) {
                              final net = networks[idx];
                              final selected = _ssidCtrl.text.trim() == net.ssid;
                              return ListTile(
                                dense: true,
                                visualDensity: VisualDensity.compact,
                                leading: Icon(
                                  net.secure
                                      ? Icons.wifi_lock_rounded
                                      : Icons.wifi_rounded,
                                  size: 18,
                                  color: selected
                                      ? AppColors.techBlue
                                      : AppColors.navyBlue,
                                ),
                                title: Text(
                                  net.ssid,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: selected
                                        ? FontWeight.bold
                                        : FontWeight.w600,
                                    color: selected
                                        ? AppColors.techBlue
                                        : AppColors.textPrimary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: Text(
                                  '${net.rssi} dBm',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                onTap: () {
                                  setState(() {
                                    _ssidCtrl.text = net.ssid;
                                  });
                                },
                              );
                            },
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _ssidCtrl,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Nama Wi-Fi (SSID) wajib diisi';
                        }
                        return null;
                      },
                      decoration: InputDecoration(
                        labelText: 'Nama Wi-Fi (SSID) Tujuan',
                        labelStyle: const TextStyle(fontSize: 11),
                        hintText: 'Pilih dari daftar di atas atau ketik manual',
                        prefixIcon: const Icon(Icons.wifi_rounded, size: 18),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _passCtrl,
                      obscureText: _obscurePass,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      decoration: InputDecoration(
                        labelText: 'Password Wi-Fi',
                        labelStyle: const TextStyle(fontSize: 11),
                        hintText: 'Kosongkan jika Wi-Fi terbuka (tanpa sandi)',
                        prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePass
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 18,
                          ),
                          onPressed: () {
                            setState(() => _obscurePass = !_obscurePass);
                          },
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),

                    if (_selectedMode == 0 && provider.wifiSwitchStatus != null) ...[
                      const SizedBox(height: 10),
                      _buildBanner(
                        message:
                            'Status ESP32: ${provider.wifiSwitchStatus!.message}',
                        isError: provider.wifiSwitchStatus!.state ==
                            'failed_rollback',
                      ),
                    ],

                    if (_feedbackMessage != null) ...[
                      const SizedBox(height: 10),
                      _buildBanner(
                        message: _feedbackMessage!,
                        isError: _feedbackIsError,
                      ),
                    ],
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isSending ? null : _submitWifiConfig,
                icon: _isSending
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _isSending
                      ? 'Menghubungkan ESP32...'
                      : 'Simpan & Hubungkan ESP32 ke Wi-Fi',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: _isSending ? null : _resetEsp32Wifi,
                icon: const Icon(Icons.restart_alt_rounded, size: 16, color: AppColors.statusCritical),
                label: const Text(
                  'Reset Konfigurasi Wi-Fi ESP32 (Kembali ke Hotspot AP)',
                  style: TextStyle(fontSize: 11, color: AppColors.statusCritical),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard(
    SensorSimulationProvider provider,
    Esp32DeviceState? espState,
    bool isOnline,
  ) {
    final ssidText = _selectedMode == 1 && _localStatus != null
        ? (_localStatus!.ssid.isEmpty ? 'Belum terhubung' : _localStatus!.ssid)
        : (espState != null && espState.ssid.isNotEmpty
            ? espState.ssid
            : 'Belum terhubung');
    final ipText = _selectedMode == 1 && _localStatus != null
        ? _localStatus!.ip
        : (espState?.ip ?? '-');
    final rssiText = _selectedMode == 1 && _localStatus != null
        ? '${_localStatus!.rssi} dBm'
        : (espState != null ? '${espState.rssi} dBm' : '-');
    final activeOnline = _selectedMode == 1 && _localStatus != null
        ? _localStatus!.connected
        : isOnline;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: activeOnline
                      ? AppColors.statusNormal
                      : AppColors.statusWarning,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  activeOnline
                      ? 'ESP32 Online (${espState?.deviceId ?? _localStatus?.deviceId ?? "ESP32-DOIT"})'
                      : 'ESP32 Offline / Menunggu Koneksi Wi-Fi',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.navyBlue,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Wi-Fi: $ssidText  •  IP: $ipText  •  Sinyal: $rssiText',
            style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 3),
          Text(
            'P1 (GPIO25): ${provider.isInletPumpOn ? "ON" : "OFF"}  •  '
            'P2 (GPIO26): ${provider.isOutletPumpOn ? "ON" : "OFF"}  •  '
            'UV (GPIO18): ${provider.isUvLampOn ? "ON" : "OFF"}',
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: AppColors.techBlue,
            ),
          ),
          if (espState != null && _selectedMode == 0 && activeOnline) ...[
            const SizedBox(height: 3),
            Text(
              'SSE: ${espState.sseConnected == null ? "-" : (espState.sseConnected! ? "Aktif" : "Polling")}  •  '
              'Kontrol: ${espState.controlsReady ? "Siap" : "Sinkronisasi"}  •  '
              'Fail-safe: ${espState.failSafeActive ? "AKTIF" : "Aman"}'
              '${espState.freeHeap > 0 ? "  •  Heap: ${(espState.freeHeap / 1024).toStringAsFixed(0)}KB" : ""}',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: espState.failSafeActive
                    ? AppColors.statusCritical
                    : AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildApGuideCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: AppColors.lightTechBlue,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.techBlue.withValues(alpha: 0.2)),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cara Hubungkan ESP32 Pertama Kali / Saat Offline:',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: AppColors.navyBlue,
            ),
          ),
          SizedBox(height: 4),
          Text(
            '1. Pastikan ESP32 menyala (atau tahan tombol BOOT 3 detik).\n'
            '2. Sambungkan Wi-Fi HP ke hotspot "${Esp32WifiProvisioningService.setupApSsid}" (Password: 12345678).\n'
            '3. Tekan "Cek ESP32 & Scan Wi-Fi Sekitar", pilih Wi-Fi Anda, lalu simpan.',
            style: TextStyle(
              fontSize: 10.5,
              color: AppColors.textSecondary,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBanner({required String message, required bool isError}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isError ? AppColors.statusCriticalBg : AppColors.statusNormalBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isError
              ? AppColors.statusCriticalBorder
              : AppColors.statusNormalBorder,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.info_outline_rounded,
            size: 16,
            color:
                isError ? AppColors.statusCritical : AppColors.statusNormal,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 11,
                color: isError
                    ? AppColors.statusCritical
                    : AppColors.navyBlue,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTabButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.navyBlue : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? Colors.white : AppColors.textSecondary,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: selected ? Colors.white : AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
