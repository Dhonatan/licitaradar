# Agency pages (/orgaos/:cnpj) list and count the tenders of one agency.
class AddIndexOnTendersAgencyCnpj < ActiveRecord::Migration[8.1]
  def change
    add_index :tenders, :agency_cnpj
  end
end
