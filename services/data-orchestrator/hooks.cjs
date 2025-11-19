module.exports = class ItemBatcherHook {
  constructor(serverless, options) {
    this.serverless = serverless;
    this.options = options;

    this.hooks = {
      "before:package:initialize": this.removeItemBatcherForLocal.bind(this),
      "before:package:createDeploymentArtifacts": this.removeItemBatcherForLocal.bind(this),
    };
  }

  removeItemBatcherForLocal() {
    const stage = this.serverless.service.provider.stage || this.options.stage || "local";

    if (stage === "local") {
      this.serverless.cli.log(`[ItemBatcherHook] Removing ItemBatcher for local stage (LocalStack doesn't support it)`);

      const stateMachines = this.serverless.service.stepFunctions?.stateMachines;
      if (!stateMachines) {
        this.serverless.cli.log("[ItemBatcherHook] No state machines found");
        return;
      }

      Object.keys(stateMachines).forEach((stateMachineName) => {
        const stateMachine = stateMachines[stateMachineName];
        let definition = stateMachine.definition;

        if (typeof definition === "function") {
          this.serverless.cli.log(`[ItemBatcherHook] Definition is a function, skipping ${stateMachineName}`);
          return;
        }

        if (!definition?.States) {
          this.serverless.cli.log(`[ItemBatcherHook] No States found in ${stateMachineName}`);
          return;
        }

        if (definition.States.ProcessCsvMap) {
          if ("ItemBatcher" in definition.States.ProcessCsvMap) {
            delete definition.States.ProcessCsvMap.ItemBatcher;
            this.serverless.cli.log(`[ItemBatcherHook] Removed ItemBatcher from ProcessCsvMap`);
          }
        }

        if (definition.States.ProcessJsonMap) {
          if ("ItemBatcher" in definition.States.ProcessJsonMap) {
            delete definition.States.ProcessJsonMap.ItemBatcher;
            this.serverless.cli.log(`[ItemBatcherHook] Removed ItemBatcher from ProcessJsonMap`);
          }
        }
      });
    }
  }
};
