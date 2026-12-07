import firebase from "firebase/compat/app";
import "firebase/compat/auth";
import "firebase/compat/firestore";

type SyncSnapshot = {
  data: () => Record<string, unknown> | undefined;
  exists: boolean;
};

describe("Firestore multi-device sync", () => {
  const projectId = "rent-ledger-sync-test";
  const host = process.env.FIRESTORE_EMULATOR_HOST ?? "127.0.0.1:8080";
  const [firestoreHost, firestorePort] = host.split(":");
  const authPort = Number(process.env.FIREBASE_AUTH_EMULATOR_PORT ?? 9099);

  it("propagates writes in both directions between clients", async () => {
    const options = { apiKey: "fake-api-key", authDomain: "localhost", projectId };
    const appA = firebase.initializeApp(options, "sync-device-a");
    const appB = firebase.initializeApp(options, "sync-device-b");
    const authA = appA.auth();
    const authB = appB.auth();
    const deviceA = appA.firestore();
    const deviceB = appB.firestore();

    authA.useEmulator(`http://${firestoreHost}:${authPort}`);
    authB.useEmulator(`http://${firestoreHost}:${authPort}`);
    deviceA.useEmulator(firestoreHost, Number(firestorePort));
    deviceB.useEmulator(firestoreHost, Number(firestorePort));

    const email = `sync-${Date.now()}@example.com`;
    const password = "sync-test-password";
    const user = await authA.createUserWithEmailAndPassword(email, password);
    await authB.signInWithEmailAndPassword(email, password);
    const reference = deviceA
      .collection("users")
      .doc(user.user!.uid)
      .collection("devices")
      .doc("device-b");

    try {
      const fromA = new Promise<SyncSnapshot>((resolve) => {
        const unsubscribe = deviceB.doc(reference.path).onSnapshot((snapshot) => {
          if (snapshot.exists && snapshot.data()?.revision === 1) {
            unsubscribe();
            resolve(snapshot);
          }
        });
      });
      await reference.set({ source: "device-a", revision: 1 });
      expect((await fromA).data()).toEqual({ source: "device-a", revision: 1 });

      const fromB = new Promise<SyncSnapshot>((resolve) => {
        const unsubscribe = deviceA.doc(reference.path).onSnapshot((snapshot) => {
          if (snapshot.data()?.revision === 2) {
            unsubscribe();
            resolve(snapshot);
          }
        });
      });
      await deviceB.doc(reference.path).update({ source: "device-b", revision: 2 });
      expect((await fromB).data()).toEqual({ source: "device-b", revision: 2 });
    } finally {
      await deviceA.doc(reference.path).delete();
      await authA.signOut();
      await authB.signOut();
      await appA.delete();
      await appB.delete();
    }
  }, 15000);
});
