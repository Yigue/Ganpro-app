import {StyleSheet} from 'react-native';
import {colors, spacing, typography} from '@theme/index';
export const eventActionStyles = StyleSheet.create({
  sheet: { backgroundColor: colors.surfaceElevated },
  indicator: { backgroundColor: colors.border, width: 40 },
  content: {padding: spacing.lg, paddingBottom: spacing.xxl, gap: spacing.md,},
  title: {color: colors.textPrimary, fontSize: typography.sizes.xl, fontWeight: typography.weights.bold,},
  rfidText: {
    color: colors.primary, fontSize: typography.sizes.md, fontWeight: typography.weights.bold,
    fontVariant: ['tabular-nums'],
  },
  carenciaBanner: {
    backgroundColor: colors.errorAlpha, borderWidth: 1, borderColor: colors.error, borderRadius: 12,
    padding: spacing.md, gap: 4,
  },
  carenciaBannerTitle: {
    color: colors.error, fontSize: typography.sizes.md, fontWeight: typography.weights.bold,
  },
  carenciaBannerBody: {
    color: colors.error, fontSize: typography.sizes.sm, fontWeight: typography.weights.semibold,
  },
  carenciaBannerSub: {color: colors.textSecondary, fontSize: typography.sizes.xs,},
  actionsGrid: {flexDirection: 'row', flexWrap: 'wrap', gap: spacing.sm,},
  actionButton: {
    width: '30%', flexGrow: 1, minHeight: spacing.touchTargetLg, borderRadius: 16, borderWidth: 2,
    borderColor: colors.border, backgroundColor: colors.surface, alignItems: 'center',
    justifyContent: 'center', gap: spacing.xs, paddingVertical: spacing.sm,
  },
  actionButtonDisabled: {opacity: 0.35,},
  actionIcon: { fontSize: 28 },
  actionIconDisabled: { opacity: 0.5 },
  actionLabel: {
    color: colors.textSecondary, fontSize: typography.sizes.sm, fontWeight: typography.weights.semibold,
    textAlign: 'center',
  },
  actionLabelDisabled: { color: colors.textDisabled },
  actionDisabledTag: {
    color: colors.error, fontSize: typography.sizes.xs, fontWeight: typography.weights.semibold,
  },
  fieldSection: { gap: spacing.sm },
  fieldLabel: {
    color: colors.textSecondary, fontSize: typography.sizes.xs, fontWeight: typography.weights.bold,
    letterSpacing: 1.5, textTransform: 'uppercase',
  },
  textInput: {
    backgroundColor: colors.surface, borderRadius: 12, borderWidth: 1, borderColor: colors.border,
    color: colors.textPrimary, fontSize: typography.sizes.lg, fontWeight: typography.weights.bold,
    paddingHorizontal: spacing.md, height: spacing.touchTarget,
  },
  textInputMultiline: {
    height: 80, paddingTop: spacing.sm, textAlignVertical: 'top', fontSize: typography.sizes.md,
    fontWeight: typography.weights.regular,
  },
  loteGrid: {flexDirection: 'row', flexWrap: 'wrap', gap: spacing.sm,},
  loteOption: {
    paddingHorizontal: spacing.md, paddingVertical: spacing.sm, borderRadius: 12, borderWidth: 2,
    borderColor: colors.border, backgroundColor: colors.surface, minHeight: spacing.touchTarget,
    justifyContent: 'center',
  },
  loteOptionSelected: {borderColor: colors.primary, backgroundColor: colors.primaryAlpha,},
  loteOptionText: {
    color: colors.textSecondary, fontSize: typography.sizes.md, fontWeight: typography.weights.medium,
  },
  loteOptionTextSelected: {color: colors.primary, fontWeight: typography.weights.bold,},
  tactoRow: {flexDirection: 'row', gap: spacing.sm,},
  tactoBtn: {
    flex: 1, minHeight: spacing.touchTargetLg, borderRadius: 16, borderWidth: 2,
    borderColor: colors.border, backgroundColor: colors.surface, alignItems: 'center',
    justifyContent: 'center', gap: spacing.xs, paddingVertical: spacing.sm,
  },
  tactoBtnPrenada: {borderColor: colors.primary, backgroundColor: colors.primaryAlpha,},
  tactoBtnVacia: {borderColor: colors.error, backgroundColor: colors.errorAlpha,},
  tactoBtnIcon: { fontSize: 24 },
  tactoBtnText: {
    color: colors.textSecondary, fontSize: typography.sizes.sm, fontWeight: typography.weights.semibold,
    textAlign: 'center',
  },
  tactoBtnTextPrenada: { color: colors.primary },
  tactoBtnTextVacia: { color: colors.error },
  tactoNote: {color: colors.error, fontSize: typography.sizes.xs, fontStyle: 'italic', textAlign: 'center',},
  saveButton: { marginTop: spacing.sm },
});
