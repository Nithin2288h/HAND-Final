import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:geolocator/geolocator.dart';
import '../../providers/prediction_provider.dart';
import '../../core/theme.dart';

class AiPredictionScreen extends StatefulWidget {
  const AiPredictionScreen({super.key});

  @override
  State<AiPredictionScreen> createState() => _AiPredictionScreenState();
}

class _AiPredictionScreenState extends State<AiPredictionScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _formKey = GlobalKey<FormState>();

  // Form Controllers
  final _latCtrl = TextEditingController();
  final _lngCtrl = TextEditingController();
  final _tempCtrl = TextEditingController();
  final _humidityCtrl = TextEditingController();
  final _rainfallCtrl = TextEditingController();
  final _windCtrl = TextEditingController();
  final _pressureCtrl = TextEditingController();
  final _countryCtrl = TextEditingController(text: 'India');
  final _stateCtrl = TextEditingController();
  final _districtCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _csvInputCtrl = TextEditingController();
  final _searchLocationCtrl = TextEditingController();

  final List<Map<String, dynamic>> _quickCities = const [
    {'name': 'Chennai', 'lat': 13.0827, 'lon': 80.2707},
    {'name': 'Mumbai', 'lat': 19.0760, 'lon': 72.8777},
    {'name': 'Bengaluru', 'lat': 12.9716, 'lon': 77.5946},
    {'name': 'Delhi', 'lat': 28.6139, 'lon': 77.2090},
    {'name': 'Shimla', 'lat': 31.1048, 'lon': 77.1734},
    {'name': 'Kolkata', 'lat': 22.5726, 'lon': 88.3639},
    {'name': 'Hyderabad', 'lat': 17.3850, 'lon': 78.4867},
    {'name': 'Cherrapunji', 'lat': 25.2702, 'lon': 91.7323},
    {'name': 'Kochi', 'lat': 9.9312, 'lon': 76.2673},
    {'name': 'Jaipur', 'lat': 26.9124, 'lon': 75.7873},
  ];

  String _season = 'Monsoon';
  int _month = 7;
  int _historyPage = 0;
  bool _gpsLoading = false;
  DateTime? _startDate;
  DateTime? _endDate;

  void _selectLocation({required double lat, required double lon, String? cityName}) {
    setState(() {
      _latCtrl.text = lat.toStringAsFixed(4);
      _lngCtrl.text = lon.toStringAsFixed(4);
      if (cityName != null && cityName.isNotEmpty) {
        _cityCtrl.text = cityName;
      }
    });
    _fetchWeatherDetails();
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<PredictionProvider>();
      provider.fetchAnalytics();
      provider.fetchHistory(page: 0);
      provider.fetchDatasetPreview();
      _autoDetectCurrentLocation(showToast: false);
    });
  }

  Future<void> _autoDetectCurrentLocation({bool showToast = true}) async {
    setState(() => _gpsLoading = true);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted && showToast) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please enable GPS Location Services on your device'), backgroundColor: AppTheme.warning),
          );
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        if (mounted && showToast) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location permission denied. Please grant location permission in phone settings.'), backgroundColor: AppTheme.danger),
          );
        }
        return;
      }

      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 12),
          ),
        );
      } catch (_) {
        pos = await Geolocator.getLastKnownPosition();
      }

      if (pos != null && mounted) {
        setState(() {
          _latCtrl.text = pos!.latitude.toStringAsFixed(4);
          _lngCtrl.text = pos!.longitude.toStringAsFixed(4);
        });
        await _fetchWeatherDetails();
      }
    } catch (e) {
      if (mounted && showToast) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to detect GPS: ${e.toString()}'), backgroundColor: AppTheme.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _gpsLoading = false);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _tempCtrl.dispose();
    _humidityCtrl.dispose();
    _rainfallCtrl.dispose();
    _windCtrl.dispose();
    _pressureCtrl.dispose();
    _countryCtrl.dispose();
    _stateCtrl.dispose();
    _districtCtrl.dispose();
    _cityCtrl.dispose();
    _csvInputCtrl.dispose();
    _searchLocationCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchWeatherDetails() async {
    final lat = double.tryParse(_latCtrl.text);
    final lon = double.tryParse(_lngCtrl.text);
    if (lat == null || lon == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter valid coordinates'), backgroundColor: AppTheme.danger),
      );
      return;
    }

    final provider = context.read<PredictionProvider>();
    await provider.fetchWeather(lat, lon);
    
    if (provider.weatherData != null) {
      final data = provider.weatherData!;
      setState(() {
        _tempCtrl.text = data['temperature'].toString();
        _humidityCtrl.text = data['humidity'].toString();
        _windCtrl.text = data['wind_speed'].toString();
        _pressureCtrl.text = data['pressure'].toString();
        _rainfallCtrl.text = data['rainfall'].toString();
        _countryCtrl.text = data['country'].toString();
        _stateCtrl.text = data['state'].toString();
        _districtCtrl.text = data['district'].toString();
        _cityCtrl.text = data['city'].toString();
        _season = data['season'].toString();
        _month = data['month'] as int;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Weather loaded for: ${data['city']}'), backgroundColor: AppTheme.success),
      );
    } else if (provider.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(provider.errorMessage!), backgroundColor: AppTheme.danger),
      );
    }
  }

  Future<void> _runPredict() async {
    if (!_formKey.currentState!.validate()) return;
    
    final Map<String, dynamic> inputs = {
      'latitude': double.parse(_latCtrl.text),
      'longitude': double.parse(_lngCtrl.text),
      'temperature': double.parse(_tempCtrl.text),
      'humidity': double.parse(_humidityCtrl.text),
      'rainfall': double.parse(_rainfallCtrl.text),
      'wind_speed': double.parse(_windCtrl.text),
      'pressure': double.parse(_pressureCtrl.text),
      'season': _season,
      'month': _month,
      'country': _countryCtrl.text.trim(),
      'state': _stateCtrl.text.trim(),
      'district': _districtCtrl.text.trim(),
      'city': _cityCtrl.text.trim()
    };

    final provider = context.read<PredictionProvider>();
    final ok = await provider.predictRisk(inputs);
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Risk analysis complete'), backgroundColor: AppTheme.success),
      );
      provider.fetchAnalytics(); // Refresh analytics
      provider.fetchHistory(page: 0); // Refresh history
    } else if (provider.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(provider.errorMessage!), backgroundColor: AppTheme.danger),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Disaster Risk Control Center'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: Theme.of(context).colorScheme.primary,
          unselectedLabelColor: Colors.grey,
          indicatorColor: Theme.of(context).colorScheme.primary,
          isScrollable: isMobile,
          tabAlignment: isMobile ? TabAlignment.start : null,
          tabs: [
            Tab(icon: const Icon(Icons.psychology_rounded), text: isMobile ? 'Predict' : 'Risk Prediction'),
            Tab(icon: const Icon(Icons.analytics_rounded), text: isMobile ? 'Analytics' : 'Analytics & Insights'),
            Tab(icon: const Icon(Icons.history_rounded), text: isMobile ? 'History' : 'Audit History'),
            Tab(icon: const Icon(Icons.dataset_rounded), text: isMobile ? 'Data' : 'Models & Data'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildPredictionTab(),
          _buildAnalyticsTab(),
          _buildHistoryTab(),
          _buildDatasetTab(),
        ],
      ),
    );
  }

  // ── PREDICTION TAB ────────────────────────────────────────────────────────
  Widget _buildPredictionTab() {
    final provider = context.watch<PredictionProvider>();
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;

    Widget formCard = Form(
      key: _formKey,
      child: Column(
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('1. Location Details & Quick City Selector', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  // Quick city selector chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ActionChip(
                          avatar: _gpsLoading 
                              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.my_location_rounded, size: 16, color: AppTheme.accent),
                          label: const Text('My GPS'),
                          backgroundColor: AppTheme.accent.withOpacity(0.12),
                          side: BorderSide(color: AppTheme.accent.withOpacity(0.3)),
                          onPressed: _gpsLoading ? null : () => _autoDetectCurrentLocation(showToast: true),
                        ),
                        const SizedBox(width: 8),
                        ..._quickCities.map((c) => Padding(
                          padding: const EdgeInsets.only(right: 6.0),
                          child: ActionChip(
                            label: Text(c['name'] as String),
                            backgroundColor: Theme.of(context).cardColor,
                            onPressed: () => _selectLocation(
                              lat: c['lat'] as double,
                              lon: c['lon'] as double,
                              cityName: c['name'] as String,
                            ),
                          ),
                        )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  // City search autocomplete
                  Autocomplete<Map<String, dynamic>>(
                    displayStringForOption: (loc) => "${loc['name']}${loc['state'] != null && (loc['state'] as String).isNotEmpty ? ', ' + (loc['state'] as String) : ''} (${loc['country'] ?? ''})",
                    optionsBuilder: (textEditingValue) async {
                      if (textEditingValue.text.length < 2) return const [];
                      return await provider.searchLocations(textEditingValue.text);
                    },
                    onSelected: (loc) {
                      final lat = (loc['latitude'] as num).toDouble();
                      final lon = (loc['longitude'] as num).toDouble();
                      _selectLocation(lat: lat, lon: lon, cityName: loc['name'] as String?);
                    },
                    fieldViewBuilder: (context, fieldCtrl, focusNode, onFieldSubmitted) {
                      return TextFormField(
                        controller: fieldCtrl,
                        focusNode: focusNode,
                        decoration: InputDecoration(
                          hintText: 'Search any city/town (e.g. Shimla, Mumbai)',
                          isDense: true,
                          prefixIcon: const Icon(Icons.search_rounded, size: 20),
                          suffixIcon: fieldCtrl.text.isNotEmpty 
                              ? IconButton(icon: const Icon(Icons.clear, size: 18), onPressed: () => fieldCtrl.clear()) 
                              : null,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _latCtrl,
                          decoration: const InputDecoration(labelText: 'Latitude', hintText: 'e.g. 13.0827'),
                          keyboardType: TextInputType.number,
                          validator: (v) => v!.isEmpty ? 'Required' : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _lngCtrl,
                          decoration: const InputDecoration(labelText: 'Longitude', hintText: 'e.g. 80.2707'),
                          keyboardType: TextInputType.number,
                          validator: (v) => v!.isEmpty ? 'Required' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: provider.weatherLoading ? null : _fetchWeatherDetails,
                      icon: provider.weatherLoading 
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.cloud_download_rounded),
                      label: const Text('Fetch Live Weather & Address'),
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accent),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _cityCtrl,
                          decoration: const InputDecoration(labelText: 'City / Locality'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _districtCtrl,
                          decoration: const InputDecoration(labelText: 'District'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _stateCtrl,
                          decoration: const InputDecoration(labelText: 'State'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _countryCtrl,
                          decoration: const InputDecoration(labelText: 'Country'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('2. Weather Parameters', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                      const Row(
                        children: [
                          Icon(Icons.sensors_rounded, size: 14, color: AppTheme.success),
                          SizedBox(width: 4),
                          Text('Live Synchronized', style: TextStyle(fontSize: 11, color: AppTheme.success, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _tempCtrl,
                          decoration: const InputDecoration(labelText: 'Temperature (°C)'),
                          keyboardType: TextInputType.number,
                          validator: (v) => v!.isEmpty ? 'Required' : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _humidityCtrl,
                          decoration: const InputDecoration(labelText: 'Humidity (%)'),
                          keyboardType: TextInputType.number,
                          validator: (v) => v!.isEmpty ? 'Required' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _rainfallCtrl,
                          decoration: const InputDecoration(labelText: 'Rainfall (mm)'),
                          keyboardType: TextInputType.number,
                          validator: (v) => v!.isEmpty ? 'Required' : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _windCtrl,
                          decoration: const InputDecoration(labelText: 'Wind Speed (km/h)'),
                          keyboardType: TextInputType.number,
                          validator: (v) => v!.isEmpty ? 'Required' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _pressureCtrl,
                          decoration: const InputDecoration(labelText: 'Pressure (hPa)'),
                          keyboardType: TextInputType.number,
                          validator: (v) => v!.isEmpty ? 'Required' : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _season,
                          decoration: const InputDecoration(labelText: 'Season'),
                          items: ['Summer', 'Monsoon', 'Winter', 'Autumn']
                              .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                              .toList(),
                          onChanged: (v) => setState(() => _season = v!),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: provider.predictLoading ? null : _runPredict,
                      icon: provider.predictLoading 
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Icon(Icons.rocket_launch_rounded),
                      label: const Text('Calculate Disaster Probabilities'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    Widget outputPanel = provider.predictionResult == null
        ? Container(
            height: isMobile ? 250 : 520,
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor.withOpacity(0.5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.query_stats_rounded, size: 64, color: Colors.grey),
                  SizedBox(height: 12),
                  Text('Awaiting risk analysis parameters', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w600)),
                  Text('Populate weather inputs and hit calculate', style: TextStyle(color: Colors.grey, fontSize: 12)),
                ],
              ),
            ),
          )
        : _buildPredictionOutputPanel(provider.predictionResult!);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: isMobile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                formCard,
                const SizedBox(height: 16),
                outputPanel,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 4,
                  child: formCard,
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 5,
                  child: outputPanel,
                ),
              ],
            ),
    );
  }

  Widget _buildPredictionOutputPanel(Map<String, dynamic> res) {
    final probs = res['predictions'] as Map<String, dynamic>;
    final levels = res['risk_levels'] as Map<String, dynamic>;
    final precautions = res['precautions'] as List<dynamic>;
    final actions = res['actions'] as List<dynamic>;
    final seismic = res['seismic_info'] as Map<String, dynamic>;
    final thresholds = (res['calibrated_decision_thresholds'] as Map<String, dynamic>?) ?? {
      'flood': 0.70, 'cyclone': 0.80, 'fire': 0.75, 'landslide': 0.65, 'drought': 0.65
    };
    final predictedDisasters = (res['predicted_disasters'] as Map<String, dynamic>?) ?? {};
    final conditionAnalysis = res['condition_analysis'] as Map<String, dynamic>?;

    return Column(
      children: [
        // 1. Environmental Condition Risk Forecast Card
        Card(
          color: Theme.of(context).colorScheme.primary.withOpacity(0.06),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Environmental Condition Risk', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                          const Text('Live Multi-Parameter Meteorological & Physical Evaluation', style: TextStyle(fontSize: 11, color: Colors.grey)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.success.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Confidence: ${res['confidence_score']}%',
                        style: const TextStyle(color: AppTheme.success, fontWeight: FontWeight.bold, fontSize: 11),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Disaster Environmental Condition Risk Progress Indicators
                ...probs.keys.map((disaster) {
                  // Extract Physical Condition Analysis Data
                  final condData = conditionAnalysis != null ? conditionAnalysis[disaster] as Map<String, dynamic>? : null;
                  final condLevel = condData?['condition_risk_level'] as String? ?? levels[disaster] as String? ?? 'LOW';
                  final double condScore = (condData?['risk_score'] as num?)?.toDouble() ?? ((probs[disaster] as int) / 100.0);
                  final int displayPct = (condScore * 100).toInt();
                  final triggered = (condData?['triggered_conditions'] as List<dynamic>?) ?? [];

                  Color col;
                  switch (condLevel.toUpperCase()) {
                    case 'CRITICAL':
                      col = Colors.purpleAccent;
                      break;
                    case 'HIGH':
                      col = AppTheme.danger;
                      break;
                    case 'MEDIUM':
                      col = AppTheme.warning;
                      break;
                    default:
                      col = AppTheme.success;
                  }

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              disaster.toUpperCase(), 
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            Text(
                              '$displayPct% ($condLevel)', 
                              style: TextStyle(color: col, fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: (condScore).clamp(0.0, 1.0),
                          backgroundColor: Colors.grey.withOpacity(0.12),
                          color: col,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        if (triggered.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          ...triggered.map((t) => Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.warning_amber_rounded, size: 12, color: col),
                                const SizedBox(width: 4),
                                Expanded(child: Text(t.toString(), style: TextStyle(fontSize: 10, color: col, fontWeight: FontWeight.w500))),
                              ],
                            ),
                          )),
                        ],
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // 2. Condition-Based Physical Risk Layer Card
        if (conditionAnalysis != null) ...[
          _buildConditionAnalysisCard(conditionAnalysis),
          const SizedBox(height: 12),
        ],
        // Historical / Alerts from USGS (Earthquake & Tsunami)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.waves_rounded, color: AppTheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Seismic Risk (Earthquake & Tsunami)', 
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _buildSeismicBadge('Earthquake Risk', seismic['earthquake_risk'] as String),
                    const SizedBox(width: 8),
                    _buildSeismicBadge('Tsunami Risk', seismic['tsunami_risk'] as String),
                  ],
                ),
                const SizedBox(height: 10),
                Text(seismic['earthquake_info'] as String, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                const SizedBox(height: 4),
                Text(seismic['tsunami_info'] as String, style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Precautions & Actions Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SOP Precautions & Actions', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                const Text('Administrative Precautions:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                ...precautions.take(3).map((p) => Text('• $p', style: const TextStyle(fontSize: 12))),
                const SizedBox(height: 8),
                const Text('Emergency Actions:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.danger)),
                ...actions.take(3).map((a) => Text('• $a', style: const TextStyle(fontSize: 12, color: AppTheme.danger))),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Prototype Notice Disclaimer Banner
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.blueGrey.withOpacity(0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.blueGrey.withOpacity(0.2)),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, size: 16, color: Colors.blueGrey),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Prototype Notice: Machine learning predictions (Standard LSTM) and physical condition rules are application-level decision support heuristics and NOT universal scientific disaster-warning thresholds.',
                  style: TextStyle(fontSize: 10, color: Colors.blueGrey, height: 1.3),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildConditionAnalysisCard(Map<String, dynamic> conditionData) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.analytics_outlined, color: AppTheme.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Physical Condition Analysis Layer',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const Text(
                        'Environmental rule-based multi-parameter evaluation',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...conditionData.keys.map((disaster) {
              final dData = conditionData[disaster] as Map<String, dynamic>?;
              if (dData == null) return const SizedBox.shrink();
              final level = dData['condition_risk_level'] as String? ?? 'LOW';
              final triggered = (dData['triggered_conditions'] as List<dynamic>?) ?? [];
              final params = (dData['contributing_parameters'] as Map<String, dynamic>?) ?? {};
              
              Color levelCol;
              switch (level.toUpperCase()) {
                case 'CRITICAL':
                  levelCol = Colors.purpleAccent;
                  break;
                case 'HIGH':
                  levelCol = AppTheme.danger;
                  break;
                case 'MEDIUM':
                  levelCol = AppTheme.warning;
                  break;
                default:
                  levelCol = AppTheme.success;
              }

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: levelCol.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: levelCol.withOpacity(0.25)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          disaster.toUpperCase(),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: levelCol.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Condition: $level',
                            style: TextStyle(color: levelCol, fontWeight: FontWeight.bold, fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                    if (triggered.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      ...triggered.map((t) => Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.warning_amber_rounded, size: 14, color: levelCol),
                            const SizedBox(width: 4),
                            Expanded(child: Text(t.toString(), style: TextStyle(fontSize: 11, color: levelCol, fontWeight: FontWeight.w600))),
                          ],
                        ),
                      )),
                    ],
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: params.entries.map((p) {
                        final pMap = p.value as Map<String, dynamic>;
                        final pVal = pMap['value'];
                        final pUnit = pMap['unit'] ?? '';
                        final pRate = pMap['rating'] ?? 'LOW';
                        Color pCol = pRate == 'CRITICAL' ? Colors.purpleAccent : (pRate == 'HIGH' ? AppTheme.danger : (pRate == 'MEDIUM' ? AppTheme.warning : Colors.grey));
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Theme.of(context).cardColor,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: pCol.withOpacity(0.4)),
                          ),
                          child: Text(
                            '${p.key}: $pVal$pUnit ($pRate)',
                            style: TextStyle(fontSize: 10, color: pCol, fontWeight: FontWeight.w500),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildSeismicBadge(String label, String risk) {
    Color col = risk == 'High' ? AppTheme.danger : (risk == 'Moderate' ? AppTheme.warning : AppTheme.success);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: col.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: col.withOpacity(0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
            const SizedBox(height: 2),
            Text(risk, style: TextStyle(color: col, fontWeight: FontWeight.bold, fontSize: 14)),
          ],
        ),
      ),
    );
  }

  // ── ANALYTICS TAB ─────────────────────────────────────────────────────────
  Widget _buildAnalyticsTab() {
    final provider = context.watch<PredictionProvider>();
    if (provider.analyticsLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final data = provider.analyticsData;
    if (data == null) {
      return const Center(child: Text('No analytics records found. Perform predictions to generate.'));
    }

    final totalQueries = data['total_predictions'] as int;
    final highestRisk = data['highest_risk_disaster'] as String;
    final modelAcc = ((data['model_accuracy'] as double) * 100).toStringAsFixed(1);
    final counts = data['high_risk_counts'] as Map<String, dynamic>;

    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;

    Widget chartsSection = isMobile
        ? Column(
            children: [
              _buildBarChartCard(counts),
              const SizedBox(height: 16),
              _buildTrendChartCard(data),
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: _buildBarChartCard(counts),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 5,
                child: _buildTrendChartCard(data),
              ),
            ],
          );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: isMobile ? 1 : 3,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              mainAxisExtent: isMobile ? 80 : 100,
            ),
            children: [
              _buildMetricCard('Total Pred. Runs', '$totalQueries', Icons.query_stats_rounded, AppTheme.primary),
              _buildMetricCard('Highest Risk Peak', highestRisk, Icons.crisis_alert_rounded, AppTheme.danger),
              _buildMetricCard('AI Model Accuracy', '$modelAcc%', Icons.verified_rounded, AppTheme.success),
            ],
          ),
          const SizedBox(height: 24),
          chartsSection,
        ],
      ),
    );
  }

  Widget _buildBarChartCard(Map<String, dynamic> counts) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('High Risk Triggers count by Disaster', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 32),
            SizedBox(
              height: 250,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  maxY: (counts.values.map((v) => (v as num).toDouble()).reduce((a, b) => a > b ? a : b) + 2).toDouble(),
                  barTouchData: BarTouchData(enabled: true),
                  titlesData: FlTitlesData(
                    show: true,
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (val, meta) {
                          List<String> labels = counts.keys.toList();
                          if (val.toInt() >= 0 && val.toInt() < labels.length) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 8.0),
                              child: Text(labels[val.toInt()], style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                            );
                          }
                          return const Text('');
                        },
                      ),
                    ),
                    leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 30)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  ),
                  borderData: FlBorderData(show: false),
                  barGroups: counts.keys.toList().asMap().entries.map((entry) {
                    return BarChartGroupData(
                      x: entry.key,
                      barRods: [
                        BarChartRodData(
                          toY: (counts[entry.value] as num).toDouble(),
                          color: AppTheme.danger,
                          width: 24,
                          borderRadius: const BorderRadius.only(topLeft: Radius.circular(4), topRight: Radius.circular(4)),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTrendChartCard(Map<String, dynamic> data) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Recent Runs Risk Level Trend', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 32),
            SizedBox(
              height: 250,
              child: LineChart(
                LineChartData(
                  gridData: const FlGridData(show: true, drawVerticalLine: false),
                  titlesData: const FlTitlesData(
                    topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 30)),
                  ),
                  borderData: FlBorderData(show: false),
                  lineBarsData: [
                    LineChartBarData(
                      spots: (data['trend_trends'] as List<dynamic>?)?.asMap().entries.map((entry) {
                            final pt = entry.value as Map<String, dynamic>;
                            double avg = (pt['flood'] + pt['cyclone'] + pt['fire'] + pt['landslide'] + pt['drought']) / 5.0;
                            return FlSpot(entry.key.toDouble(), avg);
                          }).toList() ?? [],
                      isCurved: true,
                      color: AppTheme.primary,
                      barWidth: 3,
                      dotData: const FlDotData(show: true),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCard(String title, String val, IconData icon, Color color) {
    return Card(
      color: color.withOpacity(0.04),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color.withOpacity(0.15), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: color.withOpacity(0.1),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(title, style: const TextStyle(fontSize: 10, color: Colors.grey)),
                Text(val, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── HISTORY TAB ───────────────────────────────────────────────────────────
  Widget _buildHistoryTab() {
    final provider = context.watch<PredictionProvider>();

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchLocationCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Filter Location',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: () async {
                      final dates = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2030),
                      );
                      if (dates != null) {
                        setState(() {
                          _startDate = dates.start;
                          _endDate = dates.end;
                        });
                      }
                    },
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accent),
                    child: Text(_startDate == null 
                        ? 'Select Dates' 
                        : '${DateFormat('MM/dd').format(_startDate!)} - ${DateFormat('MM/dd').format(_endDate!)}'),
                  ),
                  const SizedBox(width: 12),
                  if (_startDate != null)
                    IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(() {
                        _startDate = null;
                        _endDate = null;
                      }),
                    ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: () {
                      provider.fetchHistory(
                        location: _searchLocationCtrl.text,
                        startDate: _startDate?.toIso8601String(),
                        endDate: _endDate?.toIso8601String(),
                        page: 0,
                      );
                      setState(() => _historyPage = 0);
                    },
                    child: const Text('Filter Logs'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: provider.historyLoading
                ? const Center(child: CircularProgressIndicator())
                : provider.historyRecords.isEmpty
                    ? const Center(child: Text('No matching history logs found.'))
                    : Card(
                        child: ListView.separated(
                          itemCount: provider.historyRecords.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, idx) {
                            final row = provider.historyRecords[idx];
                            return ListTile(
                              leading: const Icon(Icons.shield_rounded, color: AppTheme.primary),
                              title: Text('${row['city'] ?? 'Unknown City'}, ${row['state'] ?? ''}'),
                              subtitle: Text(
                                'Run by ${row['admin_name'] ?? 'Admin'} • ${row['created_at'].toString().split('T')[0]} • Temp: ${row['temperature']}°C • Humidity: ${row['humidity']}%',
                                style: const TextStyle(fontSize: 11, color: Colors.grey),
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    'Flood: ${row['flood_prob']}%',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: row['flood_prob'] >= 70 ? AppTheme.danger : Colors.grey,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    'Cyclone: ${row['cyclone_prob']}%',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: row['cyclone_prob'] >= 70 ? AppTheme.danger : Colors.grey,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Total logs: ${provider.totalHistoryCount}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: _historyPage == 0 ? null : () {
                      setState(() => _historyPage--);
                      provider.fetchHistory(page: _historyPage);
                    },
                  ),
                  Text('Page ${_historyPage + 1} of ${provider.totalHistoryPages == 0 ? 1 : provider.totalHistoryPages}'),
                  IconButton(
                    icon: const Icon(Icons.arrow_forward),
                    onPressed: (_historyPage + 1) >= provider.totalHistoryPages ? null : () {
                      setState(() => _historyPage++);
                      provider.fetchHistory(page: _historyPage);
                    },
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── DATASET & MODEL TAB ───────────────────────────────────────────────────
  Widget _buildDatasetTab() {
    final provider = context.watch<PredictionProvider>();
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;

    Widget coreControlCard = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.tune_rounded, color: AppTheme.accent),
                const SizedBox(width: 8),
                Text('Core Model Control', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Train risk prediction algorithms (Random Forest, XGBoost, Gradient Boosting) on the current dataset. The best performing model will automatically be promoted to handle live prediction requests.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: provider.trainingLoading ? null : () async {
                  await provider.trainModel();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Model retraining sequence started in background.'), backgroundColor: AppTheme.success),
                  );
                },
                icon: provider.trainingLoading 
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.model_training_rounded),
                label: const Text('Execute "Train Model" Pipeline'),
              ),
            ),
          ],
        ),
      ),
    );

    Widget uploadCard = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.cloud_upload_rounded, color: AppTheme.primary),
                const SizedBox(width: 8),
                Text('Update Disaster CSV Dataset', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _csvInputCtrl,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Paste CSV contents here...\nExpected headers: latitude,longitude,temperature,humidity,rainfall,wind_speed,pressure,season,month,flood,cyclone,fire,landslide,drought',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  final text = _csvInputCtrl.text.trim();
                  if (text.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('CSV content is empty'), backgroundColor: AppTheme.danger),
                    );
                    return;
                  }
                  await provider.uploadDataset(text);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Dataset updated successfully.'), backgroundColor: AppTheme.success),
                  );
                  _csvInputCtrl.clear();
                },
                child: const Text('Upload & Preview CSV'),
              ),
            ),
          ],
        ),
      ),
    );

    Widget topSection = isMobile
        ? Column(
            children: [
              coreControlCard,
              const SizedBox(height: 16),
              uploadCard,
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: coreControlCard,
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 5,
                child: uploadCard,
              ),
            ],
          );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          topSection,
          const SizedBox(height: 24),
          // Dataset Table Preview
          if (provider.datasetPreview != null) ...[
            Text(
              'Active Dataset Preview (Total records: ${provider.datasetPreview!['total_records']})', 
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Latitude', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Longitude', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Temp', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Humidity', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Rainfall', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Wind Speed', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Pressure', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Season', style: TextStyle(fontWeight: FontWeight.bold))),
                      DataColumn(label: Text('Month', style: TextStyle(fontWeight: FontWeight.bold))),
                    ],
                    rows: (provider.datasetPreview!['preview'] as List<dynamic>).map((row) {
                      return DataRow(cells: [
                        DataCell(Text(row['latitude'].toString())),
                        DataCell(Text(row['longitude'].toString())),
                        DataCell(Text(row['temperature'].toString())),
                        DataCell(Text(row['humidity'].toString())),
                        DataCell(Text(row['rainfall'].toString())),
                        DataCell(Text(row['wind_speed'].toString())),
                        DataCell(Text(row['pressure'].toString())),
                        DataCell(Text(row['season'].toString())),
                        DataCell(Text(row['month'].toString())),
                      ]);
                    }).toList(),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
