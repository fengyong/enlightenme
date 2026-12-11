import { hapTasks } from '@ohos/hvigor-ohos-plugin';

interface HvigorConfig {
  system: typeof hapTasks;
  plugins: object[];
}

const config: HvigorConfig = {
  system: hapTasks,
  plugins: []
};

export default config;
