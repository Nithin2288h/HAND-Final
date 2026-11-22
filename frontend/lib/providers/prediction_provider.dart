import 'package:flutter/material.dart';
import '../services/prediction_api_service.dart';

class PredictionProvider with ChangeNotifier {
  bool _weatherLoading = false;
  bool _predictLoading = false;
  bool _trainingLoading = false;
  bool _historyLoading = false;
  bool _analyticsLoading = false;
  
  Map<String, dynamic>? _weatherData;
  Map<String, dynamic>? _predictionResult;
  Map<String, dynamic>? _analyticsData;
  List<dynamic> _historyRecords = [];
  int _totalHistoryCount = 0;
  int _totalHistoryPages = 0;
  Map<String, dynamic>? _datasetPreview;
  String? _errorMessage;

  // Getters
  bool get weatherLoading => _weatherLoading;
  bool get predictLoading => _predictLoading;
  bool get trainingLoading => _trainingLoading;
  bool get historyLoading => _historyLoading;
  bool get analyticsLoading => _analyticsLoading;
  
  Map<String, dynamic>? get weatherData => _weatherData;
  Map<String, dynamic>? get predictionResult => _predictionResult;
  Map<String, dynamic>? get analyticsData => _analyticsData;
  List<dynamic> get historyRecords => _historyRecords;
  int get totalHistoryCount => _totalHistoryCount;
  int get totalHistoryPages => _totalHistoryPages;
  Map<String, dynamic>? get datasetPreview => _datasetPreview;
  String? get errorMessage => _errorMessage;

  void clearPredictionResult() {
    _predictionResult = null;
    notifyListeners();
  }

  Future<void> fetchWeather(double lat, double lon) async {
    _weatherLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final res = await PredictionApiService.fetchWeather(lat, lon);
      if (res['success'] == true) {
        _weatherData = res['data'] as Map<String, dynamic>;
      } else {
        _errorMessage = res['message'] ?? 'Failed to fetch weather';
      }
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _weatherLoading = false;
      notifyListeners();
    }
  }

  Future<bool> predictRisk(Map<String, dynamic> inputs) async {
    _predictLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final res = await PredictionApiService.predictRisk(inputs);
      if (res['success'] != false) {
        _predictionResult = res;
        return true;
      } else {
        _errorMessage = res['message'] ?? 'Prediction failed';
        return false;
      }
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _predictLoading = false;
      notifyListeners();
    }
  }

  Future<void> trainModel() async {
    _trainingLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final res = await PredictionApiService.trainModel();
      if (res['success'] == true) {
        // Refresh analytics and history if model changed
        await fetchAnalytics();
      } else {
        _errorMessage = res['message'] ?? 'Model training trigger failed';
      }
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _trainingLoading = false;
      notifyListeners();
    }
  }

  Future<void> uploadDataset(String csvContent) async {
    _errorMessage = null;
    notifyListeners();
    try {
      final res = await PredictionApiService.uploadDataset(csvContent);
      if (res['success'] == true) {
        await fetchDatasetPreview();
      } else {
        _errorMessage = res['message'] ?? 'Dataset upload failed';
      }
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      notifyListeners();
    }
  }

  Future<void> fetchDatasetPreview() async {
    try {
      final res = await PredictionApiService.getDatasetPreview();
      if (res['success'] == true) {
        _datasetPreview = res;
      }
    } catch (e) {
      print('Failed to preview dataset: $e');
    }
    notifyListeners();
  }

  Future<void> fetchHistory({String? location, String? startDate, String? endDate, int page = 0}) async {
    _historyLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final res = await PredictionApiService.getHistory(
        location: location,
        startDate: startDate,
        endDate: endDate,
        page: page,
      );
      if (res['success'] == true) {
        _historyRecords = res['history'] as List<dynamic>;
        _totalHistoryCount = res['total'] as int;
        _totalHistoryPages = res['totalPages'] as int;
      }
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _historyLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchAnalytics() async {
    _analyticsLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final res = await PredictionApiService.getAnalytics();
      if (res['success'] == true) {
        _analyticsData = res['analytics'] as Map<String, dynamic>;
      }
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _analyticsLoading = false;
      notifyListeners();
    }
  }

  Future<List<Map<String, dynamic>>> searchLocations(String query) async {
    try {
      final res = await PredictionApiService.searchLocation(query);
      if (res['success'] == true && res['data'] != null) {
        return List<Map<String, dynamic>>.from(
          (res['data'] as List).map((x) => Map<String, dynamic>.from(x as Map)),
        );
      }
    } catch (_) {}
    return [];
  }
}
