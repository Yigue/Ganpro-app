import type { ExpoConfig, ConfigContext } from 'expo/config';
// The pilot installs alongside the field app and cannot overwrite its offline database.
const androidPreview = process.env.GANPRO_ANDROID_PREVIEW === 'true';

export default ({ config }: ConfigContext): ExpoConfig => ({
  ...config,
  name: androidPreview ? 'Ganpro Prueba' : 'Ganpro',
  slug: 'ganpro',
  version: '1.0.0',
  orientation: 'portrait',
  icon: './assets/icon.png',
  userInterfaceStyle: 'dark',
  splash: {
    image: './assets/splash.png',
    resizeMode: 'contain',
    backgroundColor: '#0A1628',
  },
  assetBundlePatterns: ['**/*'],
  ios: {
    supportsTablet: false,
    bundleIdentifier: 'com.ganpro.app',
  },
  android: {
    adaptiveIcon: {
      foregroundImage: './assets/icon.png',
      backgroundColor: '#0A1628',
    },
    package: androidPreview ? 'com.ganpro.app.preview' : 'com.ganpro.app',
  },
  extra: {
    eas: {
      projectId: 'c2e8d3b8-222e-4018-b1e3-5082fe43bd1b',
    },
  },
  plugins: [
    'expo-secure-store',
    [
      'expo-build-properties',
      {
        ios: { deploymentTarget: '15.1' },
        android: {
          compileSdkVersion: 36,
          targetSdkVersion: 36,
          minSdkVersion: 26,
          ndkVersion: '26.1.10909125',
        },
      },
    ],
    '@morrowdigital/watermelondb-expo-plugin',
    ['expo-av', { microphonePermission: false }],
    [
      'expo-notifications',
      {
        icon: './assets/icon.png',
        color: '#00D68F',
        sounds: [],
      },
    ],
  ],
});
