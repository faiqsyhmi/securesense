const functions = require("firebase-functions");
const admin = require("firebase-admin");

admin.initializeApp();

// DISABLED: This function is disabled to avoid Cloud Functions quota usage
// The app now uses client-side notifications with Firestore real-time listeners
// and local push notifications instead of server-side FCM

/*
exports.sendSOSNotification = functions
    .runWith({
      memory: "128MB", // Reduce memory from 256MB to 128MB
      timeoutSeconds: 60,
    })
    .firestore
    .document("users/{userId}/notifications/{notificationId}")
    .onCreate(async (snap, context) => {
      console.log("Cloud Function disabled - using client-side notifications");
      return null;
    });
*/

// Alternative: Simple HTTP function that could be used for testing
// but we're not using it to save quota
exports.healthCheck = functions.https.onRequest((req, res) => {
  res.json({
    status: "ok", 
    message: "Cloud Functions disabled for quota management",
    timestamp: new Date().toISOString()
  });
});
