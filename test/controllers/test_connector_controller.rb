require_relative '../test_case'

class TestConnectorController < TestCase
  CORDIS_SEARCH_URL = "https://cordis.europa.eu/search"
  CORDIS_EMPTY_SEARCH = <<~XML
    <?xml version="1.0" encoding="UTF-8"?>
    <response xmlns="http://cordis.europa.eu"><result><header><totalHits>0</totalHits></header></result></response>
  XML
  CORDIS_SEARCH = <<~XML
    <?xml version="1.0" encoding="UTF-8"?>
    <response xmlns="http://cordis.europa.eu">
      <result>
        <header><totalHits>1</totalHits></header>
        <hits>
          <hit>
            <project>
              <id>731036</id>
              <acronym>EMSO-Link</acronym>
              <title>Implementation of the Strategy to Ensure the EMSO ERIC's Long-term Sustainability</title>
              <startDate>2017-03-01</startDate>
              <endDate>2020-08-31</endDate>
              <identifiers><grantDoi>10.3030/731036</grantDoi></identifiers>
            </project>
          </hit>
        </hits>
      </result>
    </response>
  XML

  def teardown
    WebMock.reset!
  end

  def test_sources
    get '/connector/sources'
    assert last_response.ok?, last_response.body
    sources = MultiJson.load(last_response.body)
    assert_equal LinkedData.settings.connectors[:available_sources].keys.sort, sources.map { |s| s['id'] }.sort
    assert_equal 'European Union', sources.find { |s| s['id'] == 'CORDIS' }['name']
  end

  def test_projects_source_is_required
    get '/connector/projects', acronym: 'EMSO'
    assert_equal 400, last_response.status

    get '/connector/projects', acronym: 'EMSO', source: 'UNKNOWN'
    assert_equal 400, last_response.status
  end

  def test_projects_search
    stub_request(:get, CORDIS_SEARCH_URL)
      .with(query: hash_including(q: "contenttype='project' AND acronym='EMSO'"))
      .to_return(status: 200, body: CORDIS_SEARCH, headers: { 'Content-Type' => 'application/xml' })

    get '/connector/projects', acronym: 'EMSO', source: 'cordis'
    assert last_response.ok?, last_response.body
    projects = MultiJson.load(last_response.body)['collection']
    assert_equal ['EMSO-LINK'], projects.map { |p| p['acronym'] }
    assert_equal 'CORDIS', projects.first['source']
    assert_equal 'https://doi.org/10.3030/731036', projects.first['homePage']
  end

  def test_projects_not_found
    stub_request(:get, CORDIS_SEARCH_URL).with(query: hash_including({}))
      .to_return(status: 200, body: CORDIS_EMPTY_SEARCH, headers: { 'Content-Type' => 'application/xml' })

    get '/connector/projects', acronym: 'NOTHING', source: 'CORDIS'
    assert_equal 404, last_response.status
  end
end
