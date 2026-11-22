import 'api_service.dart';

class PredictionApiService {
  
  static Future<Map<String, dynamic>> fetchWeather(double lat, double lon) async {
    return await ApiService.get('/prediction/weather?lat=$lat&lon=$lon');
  }

  static Future<Map<String, dynamic>> searchLocation(String query) async {
    return await ApiService.get('/prediction/search-location?query=${Uri.encodeComponent(query)}');
  }

  static Future<Map<String, dynamic>> predictRisk(Map<String, dynamic> inputs) async {
    return await ApiService.post('/prediction/predict', inputs);
  }

  static Future<Map<String, dynamic>> trainModel() async {
    return await ApiService.post('/prediction/train', {});
  }

  static Future<Map<String, dynamic>> getDatasetPreview() async {
    return await ApiService.get('/prediction/dataset/preview');
  }

  static Future<Map<String, dynamic>> uploadDataset(String csvContent) async {
    return await ApiService.post('/prediction/dataset', {'csv': csvContent});
  }

  static Future<Map<String, dynamic>> getHistory({
    String? location,
    String? startDate,
    String? endDate,
    int page = 0,
    int size = 10,
  }) async {
    String query = 'page=$page&size=$size';
    if (location != null && location.isNotEmpty) query += '&location=${Uri.encodeComponent(location)}';
    if (startDate != null && startDate.isNotEmpty) query += '&startDate=${Uri.encodeComponent(startDate)}';
    if (endDate != null && endDate.isNotEmpty) query += '&endDate=${Uri.encodeComponent(endDate)}';
    
    return await ApiService.get('/prediction/history?$query');
  }

  static Future<Map<String, dynamic>> getAnalytics() async {
    return await ApiService.get('/prediction/analytics');
  }
}
