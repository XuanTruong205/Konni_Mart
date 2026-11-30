import { useRef, useState } from 'react';
import Constants from 'expo-constants';
import { StatusBar } from 'expo-status-bar';
import { ActivityIndicator, Image, Pressable, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context';
import { WebView } from 'react-native-webview';

function initialUrl() {
  const configured = process.env.EXPO_PUBLIC_STOREFRONT_URL?.trim();
  if (configured) return configured;
  const host = Constants.expoConfig?.hostUri;
  if (!host) return '';
  try {
    const hostname = new URL(host.includes('://') ? host : `http://${host}`).hostname;
    // An Expo tunnel relays Metro only, not the Vite/API server on port 5173.
    if (hostname === 'localhost' || hostname === '127.0.0.1' || hostname.endsWith('.exp.direct')) return '';
    return `http://${hostname.includes(':') ? `[${hostname}]` : hostname}:5173`;
  } catch { return ''; }
}
function validUrl(value: string) {
  try { const url = new URL(value); return ['http:', 'https:'].includes(url.protocol) && !url.username && !url.password && !['localhost','127.0.0.1'].includes(url.hostname); }
  catch { return false; }
}

export default function App() {
  const [url, setUrl] = useState(initialUrl);
  const [draft, setDraft] = useState(url);
  const [editing, setEditing] = useState(!validUrl(url));
  const [error, setError] = useState('');
  const webview = useRef<WebView<unknown>>(null);
  return (
    <SafeAreaProvider>
      <SafeAreaView style={styles.container} edges={['top','bottom']}>
        <StatusBar style="dark" />
        {editing ? <View style={styles.setup}>
          <Image source={require('./assets/konni-mart-logo.jpg')} style={styles.logo}/>
          <Text style={styles.heading}>KONNI MART</Text>
          <Text style={styles.subtitle}>Xem thử cửa hàng trên iPhone</Text>
          <Text style={styles.label}>Địa chỉ cửa hàng</Text>
          <TextInput accessibilityLabel="Địa chỉ Storefront" autoCapitalize="none" autoCorrect={false} keyboardType="url" placeholder="http://192.168.1.20:5173" value={draft} onChangeText={setDraft} style={styles.input}/>
          <Text style={styles.help}>Dùng địa chỉ Wi-Fi của máy tính đang chạy cửa hàng. iPhone và máy tính cần cùng mạng Wi-Fi.</Text>
          {!!error && <Text accessibilityRole="alert" style={styles.errorText}>{error}</Text>}
          <Pressable accessibilityRole="button" style={styles.button} onPress={()=>{const value=draft.trim();if(!validUrl(value)){setError('Nhập địa chỉ http hoặc https của máy tính; không dùng localhost.');return;}setUrl(value);setError('');setEditing(false);}}><Text style={styles.buttonText}>Mở cửa hàng</Text></Pressable>
        </View> : <View style={styles.content}>
          <WebView<unknown> ref={webview} source={{uri:url}} style={styles.webview} startInLoadingState allowsBackForwardNavigationGestures contentInsetAdjustmentBehavior="never"
            renderLoading={()=> <View style={styles.loading}><ActivityIndicator color="#C8102E"/><Text style={styles.help}>Đang mở KONNI MART…</Text></View>}
            onError={()=>setError('Chưa kết nối được cửa hàng. Kiểm tra máy tính vẫn đang chạy và hai thiết bị cùng Wi-Fi.')}
            onHttpError={event=>{if(event.nativeEvent.statusCode>=500)setError('Máy chủ đang bận. Bạn có thể thử tải lại.');}}/>
          {!!error && <View style={styles.errorScreen}>
            <Text style={styles.heading}>Chưa mở được cửa hàng</Text><Text style={styles.help}>{error}</Text><Text selectable style={styles.address}>{url}</Text>
            <Pressable accessibilityRole="button" style={styles.button} onPress={()=>{setError('');webview.current?.reload();}}><Text style={styles.buttonText}>Thử lại</Text></Pressable>
            <Pressable accessibilityRole="button" style={styles.link} onPress={()=>{setDraft(url);setEditing(true);setError('');}}><Text style={styles.linkText}>Đổi địa chỉ máy tính</Text></Pressable>
          </View>}
        </View>}
      </SafeAreaView>
    </SafeAreaProvider>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
    backgroundColor: '#FFFDFB',
  },
  content: {flex:1}, webview:{flex:1,backgroundColor:'#FFFDFB'},
  setup:{flex:1,justifyContent:'center',padding:28},logo:{width:76,height:76,borderRadius:38,marginBottom:18},
  heading:{fontSize:24,fontWeight:'700',color:'#2D2528',marginBottom:10},subtitle:{fontSize:15,color:'#76666C',marginBottom:30},
  label:{fontSize:13,fontWeight:'600',color:'#2D2528',marginBottom:8},input:{borderWidth:1,borderColor:'#ECDDE1',borderRadius:9,padding:14,fontSize:16,color:'#2D2528',backgroundColor:'#FFF'},
  help:{fontSize:14,lineHeight:22,color:'#76666C',marginVertical:14},button:{backgroundColor:'#C8102E',borderRadius:9,padding:16,alignItems:'center',marginTop:12},buttonText:{color:'#FFF',fontSize:15,fontWeight:'600'},
  link:{alignItems:'center',padding:16},linkText:{fontSize:14,color:'#C8102E'},errorText:{color:'#A34034',fontSize:14,lineHeight:21},
  loading:{...StyleSheet.absoluteFill,alignItems:'center',justifyContent:'center',backgroundColor:'#FFFDFB'},
  errorScreen:{...StyleSheet.absoluteFill,justifyContent:'center',padding:28,backgroundColor:'#FFFDFB'},address:{fontSize:13,color:'#76666C',marginBottom:12},
});
