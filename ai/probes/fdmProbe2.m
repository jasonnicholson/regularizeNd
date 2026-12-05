function fdmProbe2()
% 3D missing-node case and 3D scattered (linear + cubic) case with an FDM-preconditioned PCG.
addpath(fullfile(fileparts(mfilename('fullpath')), '..', '..', 'source'));
addpath(fileparts(mfilename('fullpath')));
rng(2);
nGrid = [40 50 60];
g = {linspace(0,1,nGrid(1)), linspace(0,2,nGrid(2)), linspace(0,3,nGrid(3))};
s = 0.01*[1 1 1];
f = @(X) sin(3*X(:,1)).*cos(2*X(:,2)) + X(:,3).^2/5;

[X1,X2,X3] = ndgrid(g{:});
keep = rand(nGrid) > 0.5; keep(10:25, 10:30, 20:45) = false;
xs = [X1(keep) X2(keep) X3(keep)];
cases = {'nodes 50% missing + hole', xs, "linear"; ...
         'scattered 60k linear', [rand(6e4,1)*1, rand(6e4,1)*2, rand(6e4,1)*3], "linear"; ...
         'scattered 60k cubic',  [rand(6e4,1)*1, rand(6e4,1)*2, rand(6e4,1)*3], "cubic"; ...
         'scattered 6k linear (sparse data)', [rand(6e3,1)*1, rand(6e3,1)*2, rand(6e3,1)*3], "linear"};
for i = 1:size(cases,1)
  x = cases{i,2}; y = f(x) + 0.05*randn(size(x,1),1);
  tic; zRef = regularizeNd(x, y, g, s, cases{i,3}); tRef = toc;
  tic;
  [A, L] = regularizeNdMatrices(x, g, s, cases{i,3});
  K = A'*A; for k=1:3, K = K + L{k}'*L{k}; end
  b = A'*y;
  [c, V, mu] = fdmFactors3(g, s, size(x,1));
  alpha = full(sum(sum(A'*A)))/prod(nGrid); % average row-sum of A'A
  lam = alpha + c(1)^2*mu{1} + reshape(c(2)^2*mu{2},1,[]) + reshape(c(3)^2*mu{3},1,1,[]);
  Minv = @(r) reshape(fdmApply3(V, lam, reshape(r, nGrid)),[],1);
  [z, flag, ~, it] = pcg(K, b, 1e-10, 3000, Minv);
  tP = toc;
  fprintf('%-36s regularizeNd %6.2fs | PCG+FDM flag %d it %4d %6.2fs | rel diff %.1e\n', ...
    cases{i,1}, tRef, flag, it, tP, norm(z-zRef(:))/norm(zRef(:)));
end
end

function [c, V, mu] = fdmFactors3(g, s, m)
d = numel(g); nGrid = cellfun(@numel, g);
c = zeros(1,d); V = cell(1,d); mu = cell(1,d);
for k = 1:d
  x = g{k}(:); n = numel(x);
  x1 = x(1:n-2); x2 = x(2:n-1); x3 = x(3:n);
  w = 2./[(x1-x3).*(x1-x2), (x2-x1).*(x2-x3), (x3-x1).*(x3-x2)];
  Dk = sparse(repmat((1:n-2)',1,3), [(1:n-2)' (2:n-1)' (3:n)'], w, n-2, n);
  nEq = prod(nGrid)/n*(n-2);
  c(k) = s(k)*sqrt(m/nEq)*(x(end)-x(1))^2;
  [V{k}, Mu] = eig(full(Dk'*Dk)); mu{k} = diag(Mu);
end
end

function z = fdmApply3(V, lam, r)
z = tmode(r, V, true); z = z./lam; z = tmode(z, V, false);
end

function r = tmode(r, V, transposeIt)
sz = size(r); d = numel(V);
for k = 1:d
  P = V{k}; if transposeIt, P = P.'; end
  perm = [k, 1:k-1, k+1:d];
  t = reshape(permute(r, perm), sz(k), []);
  r = ipermute(reshape(P*t, sz(perm)), perm);
end
end
