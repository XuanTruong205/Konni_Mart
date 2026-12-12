import { StatusBar } from 'expo-status-bar';
import { useMemo, useState } from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context';
import { WebView } from 'react-native-webview';

const REMOVE_OLD_SW_SCRIPT = `
(function() {
  try {
    if (window.navigator && navigator.serviceWorker && navigator.serviceWorker.getRegistrations) {
      navigator.serviceWorker.getRegistrations().then(function(regs) {
        regs.forEach(function(r) { r.unregister(); });
      });
    }
  } catch (e) {}
})();
true;
`;

export default function App() {
  const [reload, setReload] = useState(0);
  const uri = useMemo(() => {
    const base = process.env.EXPO_PUBLIC_STOREFRONT_URL || '';
    if (!base) return '';
    const sep = base.includes('?') ? '&' : '?';
    return reload ? `${base}${sep}retry=${reload}` : base;
  }, [reload]);

  const source = useMemo(() => ({ uri }), [uri]);

  return (
    <SafeAreaProvider>
      <SafeAreaView style={styles.screen}>
        <StatusBar style="dark" />
        <WebView
          key={reload}
          source={source}
          cacheEnabled={true}
          decelerationRate="normal"
          overScrollMode="never"
          allowsLinkPreview={false}
          nestedScrollEnabled={true}
          injectedJavaScriptBeforeContentLoaded={REMOVE_OLD_SW_SCRIPT}
          allowsBackForwardNavigationGestures
          contentInsetAdjustmentBehavior="never"
          renderError={() => (
            <View style={styles.error}>
              <Text>Chưa mở được KONNI MART.</Text>
              <Pressable accessibilityRole="button" onPress={() => setReload(value => value + 1)}>
                <Text style={styles.action}>Thử lại</Text>
              </Pressable>
            </View>
          )}
        />
      </SafeAreaView>
    </SafeAreaProvider>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#FFFDFB' },
  error: { flex: 1, alignItems: 'center', justifyContent: 'center', padding: 24 },
  action: { color: '#C8102E', padding: 16, fontWeight: '600' },
});
