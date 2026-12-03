classdef lsqConstrainedOptions
  % lsqConstrainedOptions holds the options of lsqConstrained, each validated when it is set ::
  %
  %   options = lsqConstrainedOptions()
  %   options = lsqConstrainedOptions(OptimalityTolerance=1e-10, Display="iter")
  %   options.MaxIterations = 500;
  %   x = lsqConstrained(C, d, A, b, Aeq, beq, lb, ub, [], options)
  %
  %% Properties
  %   **OptimalityTolerance** (default=1e-8): Tolerance on the dual residual and the complementarity gap, relative to
  %   the size of the solution's own terms. 100 times it (1e-6 at the default; at least 1e3*eps) is the relative error
  %   tolerance of each variable for exitflag 1 (see lsqConstrained).
  %
  %   **ConstraintTolerance** (default=1e-8): Tolerance on the violation of each constraint row, relative to
  %   1 + abs(its right-hand side).
  %
  %   **MaxIterations** (default=200): Maximum interior-point iterations, a nonnegative integer.
  %
  %   **Display** (default="off"): "off", "final", or "iter". "none" is accepted for "off", and a "-detailed" suffix
  %   is accepted and ignored.
  %
  % Settings written for lsqlin carry over by name: set the properties with the same names.
  %
  % See Also
  %   lsqConstrained

  % Copyright (c) 2016-2026 Jason Nicholson
  % Licensed under the MIT License
  % See LICENSE file in project root

  properties
    OptimalityTolerance {mustBePositiveFiniteScalar(OptimalityTolerance, "OptimalityTolerance")} = 1e-8
    ConstraintTolerance {mustBePositiveFiniteScalar(ConstraintTolerance, "ConstraintTolerance")} = 1e-8
    MaxIterations {mustBeIterationCount(MaxIterations)} = 200
    Display {mustBeDisplay(Display)} = "off"
  end

  methods
    function options = lsqConstrainedOptions(settings)
      arguments
        settings.OptimalityTolerance
        settings.ConstraintTolerance
        settings.MaxIterations
        settings.Display
      end
      for name = string(fieldnames(settings)).'
        options.(name) = settings.(name);
      end
    end

    function options = set.OptimalityTolerance(options, value)
      options.OptimalityTolerance = double(value);
    end

    function options = set.ConstraintTolerance(options, value)
      options.ConstraintTolerance = double(value);
    end

    function options = set.MaxIterations(options, value)
      options.MaxIterations = double(value);
    end

    function options = set.Display(options, value)
      % Stored in canonical form: "off", "final", or "iter".
      display = erase(lower(string(value)), "-detailed");
      if display == "none"
        display = "off";
      end
      options.Display = display;
    end
  end
end


function mustBePositiveFiniteScalar(value, name)
  if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ~isfinite(value) || value <= 0
    error("lsqConstrained:invalidOptions", "%s must be a positive finite real scalar.", name);
  end
end


function mustBeIterationCount(value)
  if ~isnumeric(value) || ~isreal(value) || ~isscalar(value) || ~isfinite(value) || value < 0 ...
      || value ~= round(value)
    error("lsqConstrained:invalidOptions", "MaxIterations must be a nonnegative integer.");
  end
end


function mustBeDisplay(value)
  if ~((ischar(value) && isrow(value)) || (isstring(value) && isscalar(value)))
    error("lsqConstrained:invalidOptions", "Display must be text.");
  end
  display = erase(lower(string(value)), "-detailed");
  if ~ismember(display, ["off", "none", "final", "iter"])
    error("lsqConstrained:invalidOptions", "Display must be ""off"", ""none"", ""final"", or ""iter"".");
  end
end
