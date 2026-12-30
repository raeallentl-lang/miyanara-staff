// Connects the app to Firebase Cloud Messaging. Called from lib/push.dart.
(function () {
  firebase.initializeApp({
  apiKey: "AIzaSyCrjuhu7lHJZoalvb4D6kmbJcYdsBWLvu8",
  authDomain: "miyanara-3716e.firebaseapp.com",
  projectId: "miyanara-3716e",
  storageBucket: "miyanara-3716e.firebasestorage.app",
  messagingSenderId: "587746804194",
  appId: "1:587746804194:web:d7f8ffecd9cae2057379bb"
});
  var listening = false;

  function supported() {
    return 'serviceWorker' in navigator && 'PushManager' in window &&
      'Notification' in window && firebase.messaging.isSupported();
  }

  function active(reg) {
    if (reg.active) return Promise.resolve(reg);
    return new Promise(function (done) {
      var worker = reg.installing || reg.waiting;
      worker.addEventListener('statechange', function () {
        if (worker.state === 'activated') done(reg);
      });
    });
  }

  window.miyanaraPushState = function () {
    var agent = navigator.userAgent;
    // Links opened inside Messenger or Facebook cannot receive notifications
    if (/FBAN|FBAV|FB_IAB|Messenger|Instagram/.test(agent)) return 'in-app';
    var ios = /iPhone|iPad|iPod/.test(agent) ||
      (/Macintosh/.test(agent) && navigator.maxTouchPoints > 1);
    var installed = navigator.standalone === true ||
      window.matchMedia('(display-mode: standalone)').matches;
    if (ios && !installed) return 'ios-browser';
    return supported() ? Notification.permission : 'unsupported';
  };

  window.miyanaraEnablePush = function (vapidKey) {
    if (!supported()) return Promise.resolve('');
    return Notification.requestPermission().then(function (answer) {
      if (answer !== 'granted') return '';
      return navigator.serviceWorker
        .register('firebase-messaging-sw.js', { scope: '/firebase-cloud-messaging-push-scope' })
        .then(active)
        .then(function (reg) {
          var messaging = firebase.messaging();
          if (!listening) {
            listening = true;
            // While the app is open the message comes here instead of the service worker
            messaging.onMessage(function (message) {
              var data = message.data || {};
              reg.showNotification(data.title || "Miyanara's Staff",
                { body: data.body || '', icon: '/icons/Icon-192.png' });
              if (window.miyanaraOnPush) window.miyanaraOnPush();
            });
          }
          return messaging.getToken({ vapidKey: vapidKey, serviceWorkerRegistration: reg });
        });
    });
  };
})();
