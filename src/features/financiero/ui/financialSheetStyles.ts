import {StyleSheet} from 'react-native';
import {colors, spacing, typography} from '@theme/index';
export const sheetStyles = StyleSheet.create({
  sheet: { backgroundColor: colors.surfaceElevated },
  indicator: { backgroundColor: colors.border, width: 40 },
  content: { padding: spacing.lg, paddingBottom: spacing.xxl, gap: spacing.sm },
  title: {
    color: colors.textPrimary, fontSize: typography.sizes.xl, fontWeight: typography.weights.bold,
    marginBottom: spacing.sm,
  },
  fieldLabel: {
    color: colors.textSecondary, fontSize: typography.sizes.xs, fontWeight: typography.weights.bold,
    letterSpacing: 1.5, textTransform: 'uppercase', marginTop: spacing.sm,
  },
  input: {
    backgroundColor: colors.surface, borderRadius: 12, borderWidth: 1, borderColor: colors.border,
    color: colors.textPrimary, fontSize: typography.sizes.md, paddingHorizontal: spacing.md,
    height: spacing.touchTarget,
  },
  toggleRow: { flexDirection: 'row', gap: spacing.sm },
  toggleBtn: {
    flex: 1, height: spacing.touchTarget, borderRadius: 12, borderWidth: 2, borderColor: colors.border,
    backgroundColor: colors.surface, alignItems: 'center', justifyContent: 'center',
  },
  toggleGastoActive: { borderColor: colors.error, backgroundColor: colors.errorAlpha },
  toggleIngresoActive: { borderColor: colors.primary, backgroundColor: colors.primaryAlpha },
  toggleText: {
    color: colors.textSecondary, fontSize: typography.sizes.md, fontWeight: typography.weights.medium,
  },
  toggleTextActive: { fontWeight: typography.weights.bold },
  chips: { flexDirection: 'row', gap: spacing.xs },
  chip: {
    flexDirection: 'row', alignItems: 'center', paddingHorizontal: spacing.md,
    paddingVertical: spacing.sm, borderRadius: 12, borderWidth: 1, borderColor: colors.border,
    backgroundColor: colors.surface, gap: spacing.xs,
  },
  chipIcon: { fontSize: 14 },
  chipText: { color: colors.textSecondary, fontSize: typography.sizes.sm },
  saveButton: { marginTop: spacing.lg },
});
