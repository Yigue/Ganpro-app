import {StyleSheet} from 'react-native';
import {colors, spacing, typography} from '@theme/index';
export const treatmentStyles = StyleSheet.create({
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
  inputMultiline: { height: 80, paddingTop: spacing.sm },
  rfidRow: { flexDirection: 'row', gap: spacing.sm, alignItems: 'center' },
  searchBtn: {
    backgroundColor: colors.primary, borderRadius: 12, paddingHorizontal: spacing.md,
    height: spacing.touchTarget, justifyContent: 'center',
  },
  searchBtnText: {
    color: colors.background, fontWeight: typography.weights.bold, fontSize: typography.sizes.sm,
  },
  animalFound: {
    backgroundColor: 'rgba(0,214,143,0.12)', borderRadius: 12, padding: spacing.md, borderWidth: 1,
    borderColor: colors.primary,
  },
  animalFoundText: {
    color: colors.primary, fontSize: typography.sizes.md, fontWeight: typography.weights.bold,
  },
  animalFoundSub: {color: colors.textSecondary, fontSize: typography.sizes.sm, marginTop: 2,},
  noMeds: { color: colors.textDisabled, fontSize: typography.sizes.sm, fontStyle: 'italic' },
  chipsScroll: { marginTop: spacing.xs },
  chips: { flexDirection: 'row', gap: spacing.xs },
  chip: {
    paddingHorizontal: spacing.md, paddingVertical: spacing.sm, borderRadius: 12, borderWidth: 1,
    borderColor: colors.border, backgroundColor: colors.surface, minWidth: 100,
  },
  chipActive: { borderColor: colors.warning, backgroundColor: 'rgba(255,170,0,0.12)' },
  chipText: {
    color: colors.textSecondary, fontSize: typography.sizes.sm, fontWeight: typography.weights.medium,
  },
  chipTextActive: { color: colors.warning, fontWeight: typography.weights.bold },
  chipSub: { color: colors.textDisabled, fontSize: typography.sizes.xs, marginTop: 2 },
  medInfo: {backgroundColor: colors.surface, borderRadius: 12, padding: spacing.md, gap: 4,},
  medInfoText: { color: colors.textSecondary, fontSize: typography.sizes.sm },
  saveButton: { marginTop: spacing.lg },
});
