import pandas as pd
import numpy as np
from sklearn.ensemble import IsolationForest
from sklearn.preprocessing import StandardScaler
from sklearn.pipeline import Pipeline
from sklearn.model_selection import train_test_split, cross_val_score, StratifiedKFold
from sklearn.metrics import (classification_report, confusion_matrix, 
                            roc_auc_score, average_precision_score, 
                            precision_recall_curve, roc_curve)
from sklearn.feature_selection import SelectKBest, f_classif
import joblib
from scipy import stats
import matplotlib.pyplot as plt
import seaborn as sns

# Configuration
WINDOW_SIZE = 50  # 50 samples window for rolling features
STEP_SIZE = 25     # 25 samples step for overlapping windows
RANDOM_STATE = 42
TEST_SIZE = 0.2
CV_FOLDS = 5

def load_and_preprocess_data(filepath):
    """Load and preprocess the raw sensor data with validation"""
    try:
        df = pd.read_csv(filepath, delimiter=',', header=None)
        
        # Validate expected columns
        if len(df.columns) != 11:
            raise ValueError(f"Expected 11 columns, got {len(df.columns)}")
            
        # Assign column names
        df.columns = ['label', 'timestep', 'anomaly_flag', 'accel_x', 'accel_y', 'accel_z', 
                      'gyro_x', 'gyro_y', 'gyro_z', 'lin_accel_x', 'lin_accel_y']
        
        # Validate data ranges
        for col in ['accel_x', 'accel_y', 'accel_z']:
            if (df[col].abs() > 20).any():
                print(f"Warning: Unusual values detected in {col}")
                
        # Convert timestep to datetime
        df['timestamp'] = pd.to_datetime(df['timestep'], unit='ms')
        df = df.sort_values('timestamp')
        
        # Check for missing values
        if df.isnull().sum().sum() > 0:
            print("Missing values detected. Applying interpolation...")
            df = df.interpolate()
            
        return df
    
    except Exception as e:
        print(f"Error loading data: {e}")
        raise

def calculate_composite_features(df):
    """Calculate magnitude and other composite features with validation"""
    try:
        # Acceleration magnitude
        df['accel_mag'] = np.sqrt(df['accel_x']**2 + df['accel_y']**2 + df['accel_z']**2)
        
        # Gyroscope magnitude
        df['gyro_mag'] = np.sqrt(df['gyro_x']**2 + df['gyro_y']**2 + df['gyro_z']**2)
        
        # Linear acceleration magnitude
        df['lin_accel_mag'] = np.sqrt(df['lin_accel_x']**2 + df['lin_accel_y']**2)
        
        # Jerk (derivative of acceleration)
        for axis in ['x', 'y', 'z']:
            df[f'jerk_{axis}'] = df[f'accel_{axis}'].diff().fillna(0)
        df['jerk_mag'] = np.sqrt(df['jerk_x']**2 + df['jerk_y']**2 + df['jerk_z']**2)
        
        # Orientation-independent features
        df['accel_change'] = df['accel_mag'].diff().abs().fillna(0)
        df['gyro_change'] = df['gyro_mag'].diff().abs().fillna(0)
        
        return df
    
    except Exception as e:
        print(f"Error in feature calculation: {e}")
        raise

def extract_window_features(df, window_size=WINDOW_SIZE, step_size=STEP_SIZE):
    """Extract time-series features from sliding windows with validation"""
    try:
        features = []
        valid_windows = 0
        
        for i in range(0, len(df) - window_size + 1, step_size):
            window = df.iloc[i:i+window_size]
            
            # Skip windows with insufficient data
            if len(window) < window_size * 0.9:  # Allow 10% missing
                continue
                
            window_features = {}
            
            # Sensor statistics
            sensors = {
                'accel': ['x', 'y', 'z', 'mag'],
                'gyro': ['x', 'y', 'z', 'mag'],
                'lin_accel': ['x', 'y', 'mag'],
                'jerk': ['x', 'y', 'z', 'mag']
            }
            
            for prefix, axes in sensors.items():
                for axis in axes:
                    col = f"{prefix}_{axis}"
                    if col not in window.columns:
                        continue
                        
                    values = window[col]
                    
                    # Basic statistics
                    window_features.update({
                        f'{col}_mean': values.mean(),
                        f'{col}_std': values.std(),
                        f'{col}_max': values.max(),
                        f'{col}_min': values.min(),
                        f'{col}_range': values.max() - values.min(),
                        f'{col}_median': values.median(),
                        f'{col}_skew': values.skew(),
                        f'{col}_kurtosis': values.kurtosis(),
                    })
                    
                    # Percentiles
                    for q in [10, 25, 50, 75, 90]:
                        window_features[f'{col}_p{q}'] = values.quantile(q/100)
                    
                    # Zero-crossing rate
                    window_features[f'{col}_zcr'] = ((values[:-1] * values[1:]) < 0).sum() / len(values)
                    
                    # Peak features
                    peaks, _ = stats.find_peaks(values, height=np.percentile(values, 75))
                    window_features[f'{col}_peak_count'] = len(peaks)
                    if len(peaks) > 0:
                        window_features[f'{col}_peak_mean'] = np.mean(values[peaks])
            
            # Cross-axis correlations
            window_features.update({
                'accel_xy_corr': window['accel_x'].corr(window['accel_y']),
                'accel_xz_corr': window['accel_x'].corr(window['accel_z']),
                'accel_yz_corr': window['accel_y'].corr(window['accel_z']),
                'gyro_xy_corr': window['gyro_x'].corr(window['gyro_y']),
                'gyro_xz_corr': window['gyro_x'].corr(window['gyro_z']),
                'gyro_yz_corr': window['gyro_y'].corr(window['gyro_z']),
            })
            
            # Impact detection features
            window_features.update({
                'impact_score': window['accel_mag'].max() * window['jerk_mag'].max(),
                'free_fall_duration': len(window[window['accel_mag'] < 1.5]) / window_size,
                'post_impact_variation': window['accel_mag'].tail(10).std(),
                'energy': (window['accel_mag']**2).sum(),
                'signal_entropy': stats.entropy(window['accel_mag'].value_counts(normalize=True)),
            })
            
            # Add label (majority vote in window)
            window_features['label'] = window['label'].mode()[0]
            window_features['anomaly_flag'] = window['anomaly_flag'].max()
            
            features.append(window_features)
            valid_windows += 1
        
        print(f"Extracted features from {valid_windows} valid windows")
        return pd.DataFrame(features)
    
    except Exception as e:
        print(f"Error in window feature extraction: {e}")
        raise

def evaluate_model(model, X_test, y_test):
    """Comprehensive model evaluation with visualizations"""
    try:
        # Predictions
        y_pred = model.predict(X_test)
        y_scores = model.decision_function(X_test)  # For IsolationForest
        
        # Convert to binary (1 for anomaly, 0 for normal)
        y_pred_binary = np.where(y_pred == -1, 1, 0)
        
        # Classification report
        print("\n" + "="*50)
        print("Classification Report:")
        print("="*50)
        print(classification_report(y_test, y_pred_binary, target_names=['Normal', 'Fall']))
        
        # Confusion matrix
        cm = confusion_matrix(y_test, y_pred_binary)
        plt.figure(figsize=(6, 6))
        sns.heatmap(cm, annot=True, fmt='d', cmap='Blues', 
                    xticklabels=['Normal', 'Fall'], 
                    yticklabels=['Normal', 'Fall'])
        plt.title('Confusion Matrix')
        plt.ylabel('True Label')
        plt.xlabel('Predicted Label')
        plt.show()
        
        # ROC Curve
        fpr, tpr, thresholds = roc_curve(y_test, y_scores)
        roc_auc = roc_auc_score(y_test, y_scores)
        
        plt.figure(figsize=(8, 6))
        plt.plot(fpr, tpr, color='darkorange', lw=2, 
                 label=f'ROC curve (AUC = {roc_auc:.2f})')
        plt.plot([0, 1], [0, 1], color='navy', lw=2, linestyle='--')
        plt.xlim([0.0, 1.0])
        plt.ylim([0.0, 1.05])
        plt.xlabel('False Positive Rate')
        plt.ylabel('True Positive Rate')
        plt.title('Receiver Operating Characteristic')
        plt.legend(loc="lower right")
        plt.show()
        
        # Precision-Recall Curve
        precision, recall, _ = precision_recall_curve(y_test, y_scores)
        avg_precision = average_precision_score(y_test, y_scores)
        
        plt.figure(figsize=(8, 6))
        plt.plot(recall, precision, color='blue', lw=2,
                 label=f'Precision-Recall (AP = {avg_precision:.2f})')
        plt.xlabel('Recall')
        plt.ylabel('Precision')
        plt.ylim([0.0, 1.05])
        plt.xlim([0.0, 1.0])
        plt.title('Precision-Recall Curve')
        plt.legend(loc="lower left")
        plt.show()
        
        # Feature importance (if available)
        if hasattr(model.named_steps['model'], 'feature_importances_'):
            importances = model.named_steps['model'].feature_importances_
            indices = np.argsort(importances)[::-1]
            
            plt.figure(figsize=(10, 6))
            plt.title("Feature Importances")
            plt.bar(range(X_test.shape[1]), importances[indices],
                   color="r", align="center")
            plt.xticks(range(X_test.shape[1]), 
                   [X_test.columns[i] for i in indices], rotation=90)
            plt.xlim([-1, X_test.shape[1]])
            plt.tight_layout()
            plt.show()
        
        return {
            'accuracy': (y_pred_binary == y_test).mean(),
            'roc_auc': roc_auc,
            'avg_precision': avg_precision,
            'confusion_matrix': cm
        }
    
    except Exception as e:
        print(f"Error in model evaluation: {e}")
        raise

def train_model(X, y):
    """Train the isolation forest model with pipeline and cross-validation"""
    try:
        # Create pipeline
        pipeline = Pipeline([
            ('scaler', StandardScaler()),
            ('feature_selection', SelectKBest(f_classif, k=30)),  # Select top 30 features
            ('model', IsolationForest(
                n_estimators=200,
                contamination='auto',  # Let model estimate
                random_state=RANDOM_STATE,
                n_jobs=-1,
                verbose=1,
                bootstrap=True
            ))
        ])
        
        # Cross-validation
        print("\nRunning cross-validation...")
        cv = StratifiedKFold(n_splits=CV_FOLDS, shuffle=True, random_state=RANDOM_STATE)
        cv_scores = cross_val_score(pipeline, X, y, cv=cv, scoring='roc_auc')
        print(f"CV ROC-AUC Scores: {cv_scores}")
        print(f"Mean ROC-AUC: {np.mean(cv_scores):.3f} (±{np.std(cv_scores):.3f})")
        
        # Final train-test split
        X_train, X_test, y_train, y_test = train_test_split(
            X, y, test_size=TEST_SIZE, random_state=RANDOM_STATE, stratify=y
        )
        
        # Train model
        print("\nTraining final model...")
        pipeline.fit(X_train, y_train)
        
        # Evaluate
        print("\nFinal evaluation on test set:")
        metrics = evaluate_model(pipeline, X_test, y_test)
        
        return pipeline, metrics
    
    except Exception as e:
        print(f"Error in model training: {e}")
        raise

def main():
    try:
        # Load and preprocess data
        print("Loading and preprocessing data...")
        df = load_and_preprocess_data('fall_data.csv')
        
        # Calculate composite features
        print("\nCalculating composite features...")
        df = calculate_composite_features(df)
        
        # Extract window features
        print("\nExtracting window features...")
        features = extract_window_features(df)
        
        # Prepare final dataset
        X = features.drop(['label', 'anomaly_flag'], axis=1)
        y = features['anomaly_flag']
        
        # Check class balance
        print(f"\nClass distribution:\n{y.value_counts(normalize=True)}")
        
        # Train model
        model, metrics = train_model(X, y)
        
        # Save model and metrics
        joblib.dump(model, 'fall_detection_model.pkl')
        pd.DataFrame.from_dict(metrics, orient='index').to_csv('model_metrics.csv')
        print("\nModel trained and saved successfully with metrics!")
        
        # Save feature list for reference
        pd.Series(X.columns).to_csv('model_features.csv', index=False)
        
    except Exception as e:
        print(f"\nError in main execution: {e}")

if __name__ == '__main__':
    main()