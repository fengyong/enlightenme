import { common } from '@kit.AbilityKit';

export function abilityContext(): common.UIAbilityContext {
  const context: common.UIAbilityContext | undefined = AppStorage.get<common.UIAbilityContext>('context');
  if (!context) {
    throw new Error('AppStorage 中缺少 context，EntryAbility.onCreate 未执行');
  }
  return context;
}
