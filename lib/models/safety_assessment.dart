import 'package:active/features/navigation/data/models/route_result.dart';

class SafetyAssessment {
  const SafetyAssessment({
    required this.safetyScore,
    required this.confidence,
    required this.reasoning,
    required this.riskFactors,
    required this.positiveFactors,
  });

  final int safetyScore;
  final int confidence;
  final String reasoning;
  final List<String> riskFactors;
  final List<String> positiveFactors;

  factory SafetyAssessment.fromJson(Map<String, dynamic> json) {
    return SafetyAssessment(
      safetyScore: json['safety_score'] as int,
      confidence: json['confidence'] as int,
      reasoning: json['reasoning'] as String,
      riskFactors: (json['risk_factors'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
      positiveFactors: (json['positive_factors'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'safety_score': safetyScore,
        'confidence': confidence,
        'reasoning': reasoning,
        'risk_factors': riskFactors,
        'positive_factors': positiveFactors,
      };
}

class RouteWithSafety {
  const RouteWithSafety({
    required this.route,
    required this.assessment,
  });

  final RouteResult route;
  final SafetyAssessment assessment;

  factory RouteWithSafety.fromJson(Map<String, dynamic> json) {
    return RouteWithSafety(
      route: RouteResult.fromApiResponse(
          json['route'] as Map<String, dynamic>),
      assessment: SafetyAssessment.fromJson(
          json['assessment'] as Map<String, dynamic>),
    );
  }

  Map<String, dynamic> toJson() => {
        'route': {
          'encodedPolyline': route.encodedPolyline,
          'distanceMeters': route.distanceMeters,
          'durationSeconds': route.durationSeconds,
        },
        'assessment': assessment.toJson(),
      };
}

class SafetyAlert {
  const SafetyAlert({
    required this.alert,
    required this.message,
    required this.severity,
    required this.safetyScore,
  });

  final bool alert;
  final String message;
  final String severity;
  final int safetyScore;

  factory SafetyAlert.fromJson(Map<String, dynamic> json) {
    return SafetyAlert(
      alert: json['alert'] as bool? ?? false,
      message: json['message'] as String? ?? '',
      severity: json['severity'] as String? ?? 'medium',
      safetyScore: json['safety_score'] as int? ?? 100,
    );
  }

  Map<String, dynamic> toJson() => {
        'alert': alert,
        'message': message,
        'severity': severity,
        'safety_score': safetyScore,
      };

  bool get isHighSeverity => severity == 'high';
}
