// Firebase Web SDK Configuration for CrediControl Admin
// Project: credicontrol-m2zpx
// Linked Android App: 1:1041045698297:android:eedd43edf134a16cc71428
// Web App ID: 1:1041045698297:web:bae291f3a668e0c6c71428

import { initializeApp } from "https://www.gstatic.com/firebasejs/11.3.0/firebase-app.js";
import { 
  getAuth, 
  signInWithEmailAndPassword, 
  createUserWithEmailAndPassword, 
  signOut, 
  onAuthStateChanged,
  sendPasswordResetEmail
} from "https://www.gstatic.com/firebasejs/11.3.0/firebase-auth.js";
import { 
  getFirestore, 
  collection, 
  doc, 
  addDoc, 
  updateDoc, 
  deleteDoc, 
  getDocs, 
  getDoc, 
  query, 
  where, 
  orderBy, 
  onSnapshot, 
  serverTimestamp, 
  Timestamp,
  runTransaction 
} from "https://www.gstatic.com/firebasejs/11.3.0/firebase-firestore.js";

export const firebaseConfig = {
  projectId: "credicontrol-m2zpx",
  appId: "1:1041045698297:web:bae291f3a668e0c6c71428",
  storageBucket: "credicontrol-m2zpx.firebasestorage.app",
  apiKey: "AIzaSyAafZ6olFt2OGrVlqRX46rhsaZnvCT8E1Y",
  authDomain: "credicontrol-m2zpx.firebaseapp.com",
  messagingSenderId: "1041045698297",
  projectNumber: "1041045698297",
};

// Linked Android Application Info
export const linkedAndroidApp = {
  appId: "1:1041045698297:android:eedd43edf134a16cc71428",
  packageName: "com.credicontrol.credicontrol",
  platform: "ANDROID"
};

// Initialize Firebase
export const app = initializeApp(firebaseConfig);
export const auth = getAuth(app);
export const db = getFirestore(app);

export {
  signInWithEmailAndPassword,
  createUserWithEmailAndPassword,
  signOut,
  onAuthStateChanged,
  sendPasswordResetEmail,
  collection,
  doc,
  addDoc,
  updateDoc,
  deleteDoc,
  getDocs,
  getDoc,
  query,
  where,
  orderBy,
  onSnapshot,
  serverTimestamp,
  Timestamp,
  runTransaction
};
