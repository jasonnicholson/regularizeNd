function fdmProbe()
% Probe: is regularizeNd's operator fast-diagonalizable for grid-coincident data?
addpath(fullfile(fileparts(mfilename('fullpath')), '..', '..', 'source'));
rng(1);

%% 1) Relation between regularizeNd 1D operator and smoothn's DCT operator
n = 9;
D = spdiags(ones(n-2,1)*[1 -2 1], 0:2, n-2, n);   % interior-only second difference
R = full(D'*D);
D1 = spdiags(ones(n-1,1)*[-1 1], 0:1, n-1, n);
LN = full(D1'*D1);                                 % Neumann Laplacian (DCT-II diagonal)
u = zeros(n,1); u(1:2) = [1 -1];
v = zeros(n,1); v(end-1:end) = [1 -1];
fprintf('||LN^2 - uu^T - vv^T - R|| = %g\n', norm(LN^2 - u*u' - v*v' - R));
C = dct(eye(n)); % orthonormal DCT-II
fprintf('offdiag of DCT*LN*DCT^T: %g ; offdiag of DCT*R*DCT^T: %g\n', ...
  norm(C*LN*C' - diag(diag(C*LN*C')),'fro'), norm(C*R*C' - diag(diag(C*R*C')),'fro'));

%% 2) Class 1, 3D, data exactly on every node -> FDM exact solve vs regularizeNd
for nn = {[30 40 50]}
  nGrid = nn{1};
  g = arrayfun(@(k) linspace(0, k, nGrid(k)), 1:3, 'UniformOutput', false);
  g{2} = sort([0, cumsum(rand(1,nGrid(2)-1))]); % non-uniform axis on purpose
  [X1,X2,X3] = ndgrid(g{:});
  y = sin(X1).*cos(X2) + X3/3 + 0.1*randn(size(X1));
  s = [0.01 0.05 0.002];

  tic; zRef = regularizeNd([X1(:) X2(:) X3(:)], y(:), g, s); tRef = toc;
  tic; z = fdmSolveClass1(g, y, s); tFdm = toc;
  [A,L]=regularizeNdMatrices([X1(:) X2(:) X3(:)], g, s); K=A'*A; for k=1:3, K=K+L{k}'*L{k}; end; b=A'*y(:);
  fprintf('residual: regularizeNd %.2e  FDM %.2e\n', norm(K*zRef(:)-b)/norm(b), norm(K*z(:)-b)/norm(b));
  fprintf('grid %s: rel diff %.2e   regularizeNd %.2fs   FDM %.3fs\n', mat2str(nGrid), ...
    norm(z(:)-zRef(:))/norm(zRef(:)), tRef, tFdm);
end

%% 3) Class 2, 2D, 40%% of nodes missing -> PCG with FDM preconditioner
nGrid = [200 300];
g = {linspace(0,1,nGrid(1)), linspace(0,2,nGrid(2))};
[X1,X2] = ndgrid(g{:});
keep = rand(nGrid) > 0.4;
keep(80:140, 100:200) = false; % a big hole too
y = peaks(X1*6-3, X2*3-3) + 0.2*randn(nGrid);
s = 0.01;
xs = [X1(keep) X2(keep)]; ys = y(keep);
tic; zRef = regularizeNd(xs, ys, g, s); tRef = toc;
[A, L] = regularizeNdMatrices(xs, g, [s s]);
K = A'*A; for k=1:2, K = K + L{k}'*L{k}; end
b = A'*ys;
[c, V, mu] = fdmFactors(g, [s s], numel(ys));
w = full(diag(A'*A)); alpha = mean(w);
lam = alpha + c(1)^2*mu{1} + (c(2)^2*mu{2}).';
Minv = @(r) reshape(fdmApply(V, lam, reshape(r, nGrid)),[],1);
tic; [z, flag, relres, it] = pcg(K, b, 1e-10, 2000, Minv); tPcg = toc;
fprintf('Class2 2D %s: pcg flag %d it %d  rel diff %.2e  regularizeNd %.2fs  PCG+FDM %.2fs\n', ...
  mat2str(nGrid), flag, it, norm(z-zRef(:))/norm(zRef(:)), tRef, tPcg);
dK = diag(K); tic; [~, flag2, ~, it2] = pcg(K, b, 1e-10, 5000, @(r) r./dK); fprintf('  Jacobi-PCG for comparison: flag %d it %d %.2fs\n', flag2, it2, toc);
end

function z = fdmSolveClass1(g, y, s)
nGrid = size(y);
[c, V, mu] = fdmFactors(g, s, numel(y));
lam = 1 + c(1)^2*mu{1} + reshape(c(2)^2*mu{2},1,[]) + reshape(c(3)^2*mu{3},1,1,[]);
z = fdmApply(V, lam, y);
end

function [c, V, mu] = fdmFactors(g, s, m)
d = numel(g); nGrid = cellfun(@numel, g);
c = zeros(1,d); V = cell(1,d); mu = cell(1,d);
for k = 1:d
  x = g{k}(:); n = numel(x);
  x1 = x(1:n-2); x2 = x(2:n-1); x3 = x(3:n);
  w = 2./[(x1-x3).*(x1-x2), (x2-x1).*(x2-x3), (x3-x1).*(x3-x2)];
  Dk = spdiags(w, [0 1 2], n-2, n); % spdiags fills by column for wide: rebuild explicitly
  Dk = sparse(repmat((1:n-2)',1,3), [(1:n-2)' (2:n-1)' (3:n)'], w, n-2, n);
  nEq = prod(nGrid)/n*(n-2);
  c(k) = s(k)*sqrt(m/nEq)*(x(end)-x(1))^2;
  [V{k}, Mu] = eig(full(Dk'*Dk)); mu{k} = diag(Mu);
end
end

function z = fdmApply(V, lam, r)
% z = V * diag(1./lam) * V' * r, with V = kron of 1D eigenvector matrices
z = tmode(r, V, true); z = z./lam; z = tmode(z, V, false);
end

function r = tmode(r, V, transposeIt)
sz = size(r); d = numel(V);
for k = 1:d
  P = V{k}; if transposeIt, P = P.'; end
  perm = [k, 1:k-1, k+1:d];
  t = reshape(permute(r, perm), sz(k), []);
  t = P*t;
  r = ipermute(reshape(t, sz(perm)), perm);
end
end
