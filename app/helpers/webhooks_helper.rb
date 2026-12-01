module WebhooksHelper
  def webhook_status_badge(webhook_endpoint)
    if webhook_endpoint.active_in_database
      tag.span("ativo", class: "badge badge--ok")
    else
      tag.span("desativado", class: "badge badge--closed")
    end
  end

  def delivery_status_badge(delivery)
    case delivery.status
    when "succeeded" then tag.span("entregue", class: "badge badge--ok")
    when "failed" then tag.span("falhou", class: "badge badge--urgent")
    else
      text = delivery.next_attempt_at ? "nova tentativa em #{date_time_br(delivery.next_attempt_at)}" : "na fila"
      tag.span(text, class: "badge badge--soon")
    end
  end
end
