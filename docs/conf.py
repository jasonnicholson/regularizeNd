# Configuration file for the Sphinx documentation builder.
#
# For the full list of built-in configuration values, see the documentation:
# https://www.sphinx-doc.org/en/master/usage/configuration.html

# -- Project information -----------------------------------------------------
# https://www.sphinx-doc.org/en/master/usage/configuration.html#project-information

project = 'regularizeNd'
copyright = '2025, Jason H. Nicholson'
author = 'Jason H. Nicholson'

# Note the version and release numbers must follow the format
# version = '\d+\.\d+\.\d+' 
version = '3.3.0'
release = '3.3.0'

# -- General configuration ---------------------------------------------------
# https://www.sphinx-doc.org/en/master/usage/configuration.html#general-configuration

extensions = [
    'sphinx.ext.autodoc',
    'sphinxcontrib.matlab',
    'myst_parser',
    'sphinx.ext.mathjax',
    'sphinx.ext.napoleon',
    'sphinx.ext.autodoc'
]

matlab_src_code_project_root = '../source'
matlab_src_exclude_patterns = [
  '+internal/' # Exclude the internal namespace
  ]
matlab_api_check_rules = {
    'description': 'error',
    'method-description': 'warning',
    'inputs': 'error',
    'outputs': 'error',
    'name-value': 'error',
    'sidecar-documented': 'error',
    'sidecar-links': 'error',
}

templates_path = ['_templates']
exclude_patterns = ['_build', 'Thumbs.db', '.DS_Store', 'lsqConstrained_spec.md', 'lsqConstrained_algorithm.md']  # development documents, not user docs

source_suffix = {
    '.rst': 'restructuredtext',
    '.md': 'markdown'
}

myst_enable_extensions = [
    'dollarmath'
]



# -- Options for HTML output -------------------------------------------------
# https://www.sphinx-doc.org/en/master/usage/configuration.html#options-for-html-output

html_theme = 'furo'
html_static_path = ['_static']


# Napoleon settings
napoleon_google_docstring = True
napoleon_numpy_docstring = False
napoleon_include_init_with_doc = False
napoleon_include_private_with_doc = False
napoleon_include_special_with_doc = True
napoleon_use_admonition_for_examples = False
napoleon_use_admonition_for_notes = False
napoleon_use_admonition_for_references = False
napoleon_use_ivar = False
napoleon_use_param = True
napoleon_use_rtype = True
napoleon_preprocess_types = False
napoleon_type_aliases = None
napoleon_attr_annotations = True
# napoleon_custom_sections = ["Description",
#                             ]


primary_domain = "mat"
highlight_language = "matlab"