import React from 'react';
import {View, Text} from 'react-native';
import {format} from 'date-fns';
import {es} from 'date-fns/locale';
import {eventActionStyles as styles} from './eventActionStyles';
export function EventWithdrawalBanner({until}: {until: number}) {
  return <View style={styles.carenciaBanner}>
    <Text style={styles.carenciaBannerTitle}>⚠️ EN CARENCIA</Text>
    <Text style={styles.carenciaBannerBody}>Libre el {format(new Date(until), 'dd/MM/yyyy', {locale: es})}
      {' · '}{Math.ceil((until - Date.now()) / 86_400_000)} días restantes</Text>
    <Text style={styles.carenciaBannerSub}>Vacunación deshabilitada hasta que expire la carencia</Text>
  </View>;
}
