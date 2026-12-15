class ProjectsController < ApplicationController

  ##
  # Ontology projects
  get "/ontologies/:acronym/projects" do
    check_last_modified_collection(LinkedData::Models::Project)
    ont = Ontology.find(params["acronym"]).include(projects: LinkedData::Models::Project.goo_attrs_to_load(includes_param)).first
    error 404, "You must provide a valid `acronym` to retrieve an ontology" if ont.nil?
    reply ont.projects
  end

  namespace "/ontologies/:acronym/projects" do

    put '/:project' do
      update_project_ontologies(:add)
    end

    delete '/:project' do
      update_project_ontologies(:remove)
    end

    private

    def update_project_ontologies(action)
      ont = Ontology.find(params["acronym"]).first
      error 404, "You must provide a valid `acronym` to retrieve an ontology" if ont.nil?
      ont.bring(:acronym, :name, :administeredBy)
      check_write_access(ont)

      project = LinkedData::Models::Project.find(params["project"]).first
      error 404, "Project #{params["project"]} was not found." if project.nil?
      project.bring_remaining

      ontologies = Array(project.ontologyUsed)
      halt 204 if ontologies.any? { |o| o.id == ont.id } == (action == :add)

      project.ontologyUsed = action == :add ? ontologies + [ont] : ontologies.reject { |o| o.id == ont.id }
      error 422, "Project #{project.acronym} must keep at least one ontology" if project.ontologyUsed.empty?
      project.updated = DateTime.now
      error 422, project.errors unless project.valid?
      project.save(override_security: true)

      begin
        LinkedData::Utils::Notifications.project_ontology_changed(project, ont, current_user, action)
      rescue StandardError => e
        LOGGER.error "Project #{project.acronym} notification failed: #{e.message}"
      end
      halt 204
    end
  end

  namespace "/projects" do

    MODEL = LinkedData::Models::Project
    ID_SYMBOL = :acronym
    ID_NAME = 'Project'

    # Display all projects
    get do
      check_last_modified_collection(LinkedData::Models::Project)
      reply MODEL.where.include(MODEL.goo_attrs_to_load(includes_param)).to_a
    end

    # Retrieve a single project, by unique project identifier (id)
    get '/:acronym' do
      check_last_modified_collection(LinkedData::Models::Project)
      id = params[ID_SYMBOL]
      m = MODEL.find(id).include(MODEL.goo_attrs_to_load(includes_param)).first
      if m.nil?
        error 404, "#{ID_NAME} #{id} was not found."
      end
      reply 200, m
    end

    # Create project
    post do
      create_project
    end

    # Create project via a constructed URL
    put '/:acronym' do
      create_project
    end

    # Update an existing submission of a project
    patch '/:acronym' do
      id = params[ID_SYMBOL]
      m = MODEL.find(id).include(MODEL.attributes).first
      if m.nil?
        error 404, "#{ID_NAME} #{id} was not found, cannot PATCH."
      end
      m = populate_from_params(m, params)
      m.updated = DateTime.now
      if m.valid?
        m.save
        halt 204
      else
        error 422, m.errors
      end
    end

    delete '/:acronym' do
      id = params[ID_SYMBOL]
      m = MODEL.find(id).first
      if m.nil?
        error 404, "#{ID_NAME} #{id} was not found."
      else
        m.delete
        halt 204
      end
    end

    private

    def create_project
      params ||= @params
      id = params[ID_SYMBOL] || params[ID_SYMBOL.to_s]
      m = MODEL.find(id).first
      unless m.nil?
        error 409, "#{ID_NAME} #{id} already exists. Submit updates using HTTP PATCH instead of PUT."
      end
      m = instance_from_params(MODEL, params)
      if m.valid?
        m.save
        reply 201, m
      else
        error 422, m.errors
      end
    end

  end
end
