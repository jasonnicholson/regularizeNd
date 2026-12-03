Documentation
==========================

An 8-part tutorial series, additional regularizeNd insights, and a deeper dive into the package are available on the project page below. The material overlaps with the Examples section, but is not identical.

`regularizeNd page <https://jasonhnicholson.com/pages/regularizeNd/>`_


.. toctree::
   :maxdepth: 1
   :caption: Pages
   :hidden:

   examples
   developer_guide
   theory_regularizer
   changelog
   


Constrained solvers
-------------------

regularizeNdMatrices returns the least squares matrices of a fit, so constraints (monotonicity, bounds, equalities)
can be added and the constrained problem solved directly. lsqConstrained is the solver provided with regularizeNd for
this. If you have the Optimization Toolbox, lsqlin is an industrial-grade general solver for the same problem, with
the same argument order; lsqConstrained aims to be competitive with it on regularizeNd problems, without guarantees.
lsqConstrainedAlternative is for small to medium problems only and is kept for compatibility.

lsqConstrained
--------------
.. autofunction:: lsqConstrained.m

lsqConstrainedOptions
---------------------
.. autoclass:: lsqConstrainedOptions

lsqConstrainedAlternative
-------------------------
.. autofunction:: lsqConstrainedAlternative.m

monotonicConstraint
--------------------
.. autofunction:: monotonicConstraint.m

regularizeNd
------------
.. autofunction:: regularizeNd.m

regularizeNdMatrices
--------------------
.. autofunction:: regularizeNdMatrices.m
