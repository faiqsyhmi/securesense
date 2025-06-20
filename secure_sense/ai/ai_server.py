from flask import Flask, request, jsonify
import numpy as np
import joblib
import logging

app = Flask(__name__)
logging.basicConfig(level=logging.INFO)

try:
    model = joblib.load('fall_detection_model.pkl')
    logging.info("Model loaded successfully")
except Exception as e:
    logging.error(f"Model loading failed: {e}")
    raise

@app.route('/predict', methods=['POST'])
def predict():
    try:
        data = request.get_json()
        
        # Add range validation
        features = data['features']
        for val in features:
            if not isinstance(val, (int, float)):
                return jsonify({'error': 'All features must be numbers'}), 400
            if abs(val) > 20:  # Assuming reasonable sensor ranges
                return jsonify({'error': 'Feature value out of expected range'}), 400
            
        features = data['features']
        
        if len(features) != 8:
            logging.warning(f"Expected 8 features, got {len(features)}")
            return jsonify({
                'error': 'Expected exactly 8 features',
                'received': len(features),
                'expected': 8
            }), 400
            
        features_array = np.array(features).reshape(1, -1)
        prediction = model.predict(features_array)
        confidence = model.decision_function(features_array)
        
        response = {
            'is_fall': bool(prediction[0] == -1),
            'confidence': float(abs(confidence[0]))
        }
        
        logging.info(f"Prediction result: {response}")
        return jsonify(response)
        
    except Exception as e:
        logging.error(f"Prediction error: {str(e)}")
        return jsonify({'error': str(e)}), 500

@app.route('/health', methods=['GET'])
def health_check():
    return jsonify({'status': 'healthy'}), 200

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000, debug=False)