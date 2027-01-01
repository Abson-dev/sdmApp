# Modeling tab: one sdm_model module per method, the ensemble page, and the
# left-hand menu.

model_methods <- sdmApp::sdmApp_methods()
model_items <- data.frame(
  label = c(model_methods$label, "Ensemble"),
  header = c(
    ifelse(duplicated(model_methods$group), NA, model_methods$group),
    "Combining model predictions"
  )
)

register_menu("btn_models_", nrow(model_items), "models")

spatial_folds <- reactive(spatial_state$blocks)

# Remember projected models (or "ensemble") for the R-Code tab.
record_projection <- function(name) {
  code_state$projections <- union(shiny::isolate(code_state$projections), name)
}

model_fits <- lapply(model_methods$id, function(method) {
  sdm_model_server(
    id = method,
    method = method,
    env = env,
    occ = occ_sf,
    species = species,
    spatial_cv = spatial_folds,
    draw_enfa = draw_enfa,
    future_env = future_env,
    restored = restored,
    on_project = function() record_projection(method),
    on_null = function(n) {
      nulls <- shiny::isolate(code_state$nulls)
      nulls[[method]] <- n
      code_state$nulls <- nulls
    }
  )
})
names(model_fits) <- model_methods$id

output$ui_models_sidebar_left <- renderUI({
  menu_ui("btn_models_", model_items, "models")
})

output$ui_models_main <- renderUI({
  i <- as.integer(sub("btn_models_", "", ui_state$models))
  if (i > nrow(model_methods)) {
    return(uiOutput("ui_ensemble"))
  }
  method <- model_methods$id[[i]]
  # Not a dependency: fitting a model must not render its page again.
  fit <- isolate(tryCatch(model_fits[[method]](), error = function(e) NULL))
  sdm_model_ui(method, method, names(env()), fit)
})

output$ui_Models <- renderUI({
  if (!has_data()) {
    return(no_data_ui())
  }
  fluidRow(
    column(2, uiOutput("ui_models_sidebar_left"), class = "wb_sidebar"),
    column(10, uiOutput("ui_models_main"), class = "wb-maincolumn")
  )
})
