/// Runtime environment with variable scoping and settings.
public class Environment {
    public var variables: [String: Value] = [:]
    public var functions: [String: FunctionDef] = [:]
    public var outputs: [(Distribution, String)] = []
    public var warnings: [String] = []
    public weak var parent: Environment?

    // Settings
    public var positionOrderHighestFirst: Bool = true
    public var explodeDepth: Int = 2
    public var maximumFunctionDepth: Int = 10

    // Current recursion depth
    public var functionDepth: Int = 0

    public init() {}

    /// Look up a variable, searching parent scopes if not found locally.
    public func getVariable(_ name: String) -> Value? {
        if let val = variables[name] { return val }
        return parent?.getVariable(name)
    }

    /// Look up a function, searching parent scopes if not found locally.
    public func getFunction(_ name: String) -> FunctionDef? {
        if let f = functions[name] { return f }
        return parent?.getFunction(name)
    }

    /// Create a child scope (for function calls) that can access parent variables.
    public func childScope() -> Environment {
        let child = Environment()
        child.parent = self
        child.outputs = self.outputs
        child.warnings = self.warnings
        child.positionOrderHighestFirst = self.positionOrderHighestFirst
        child.explodeDepth = self.explodeDepth
        child.maximumFunctionDepth = self.maximumFunctionDepth
        child.functionDepth = self.functionDepth
        return child
    }

    /// Merge outputs and warnings back from child scope.
    public func mergeBack(from child: Environment) {
        self.outputs = child.outputs
        self.warnings = child.warnings
    }
}
