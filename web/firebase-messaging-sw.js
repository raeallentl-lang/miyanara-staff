// Shows notifications while the app is closed.
self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  event.waitUntil(clients.matchAll({ type: 'window', includeUncontrolled: true })
    .then(function (open) { return open.length ? open[0].focus() : clients.openWindow('/'); }));
});

importScripts('https://www.gstatic.com/firebasejs/13.5.1/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/13.5.1/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: "AIzaSyCrjuhu7lHJZoalvb4D6kmbJcYdsBWLvu8",
  authDomain: "miyanara-3716e.firebaseapp.com",
  projectId: "miyanara-3716e",
  storageBucket: "miyanara-3716e.firebasestorage.app",
  messagingSenderId: "587746804194",
  appId: "1:587746804194:web:d7f8ffecd9cae2057379bb"
});

firebase.messaging().onBackgroundMessage(function (message) {
  var data = message.data || {};
  return self.registration.showNotification(data.title || "Miyanara's Staff",
    { body: data.body || '', icon: '/icons/Icon-192.png' });
});
